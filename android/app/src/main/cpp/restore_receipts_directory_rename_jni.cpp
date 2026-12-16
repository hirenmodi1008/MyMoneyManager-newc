#include <jni.h>

#include <cerrno>
#include <cstdint>
#include <string>

#include <fcntl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace {

constexpr jint kCanonicalParent = 0;
constexpr jint kStagingParent = 1;
constexpr unsigned int kRenameNoReplace = 1U;

jlongArray MakeRenameResult(JNIEnv* env, jlong status, int error_number,
                            const struct stat* source_parent,
                            const struct stat* destination_parent) {
  const jlong values[6] = {
      status,
      static_cast<jlong>(error_number),
      source_parent == nullptr ? -1 : static_cast<jlong>(source_parent->st_dev),
      source_parent == nullptr ? -1 : static_cast<jlong>(source_parent->st_ino),
      destination_parent == nullptr ? -1 : static_cast<jlong>(destination_parent->st_dev),
      destination_parent == nullptr ? -1 : static_cast<jlong>(destination_parent->st_ino),
  };
  jlongArray result = env->NewLongArray(6);
  if (result != nullptr) env->SetLongArrayRegion(result, 0, 6, values);
  return result;
}

bool SafeLeaf(const std::string& value) {
  if (value.empty() || value.size() > 120 || value == "." || value == "..") return false;
  for (unsigned char ch : value) {
    if (!((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
          (ch >= '0' && ch <= '9') || ch == '_' || ch == '-')) return false;
  }
  return true;
}

bool ReadJavaString(JNIEnv* env, jstring input, std::string* output) {
  if (input == nullptr || output == nullptr) return false;
  const char* chars = env->GetStringUTFChars(input, nullptr);
  if (chars == nullptr) return false;
  output->assign(chars);
  env->ReleaseStringUTFChars(input, chars);
  return !output->empty() && output->front() == '/';
}

int OpenParent(int root_fd, jint parent_kind) {
  const char* name = parent_kind == kCanonicalParent
      ? "private_receipts" : "restore_staging";
  if (parent_kind != kCanonicalParent && parent_kind != kStagingParent) {
    errno = EINVAL;
    return -1;
  }
  return openat(root_fd, name, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
}

}  // namespace

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_hirenmodi1008_mymoneymanager_MainActivity_nativeRenameReceiptsDirectoryNoReplace(
    JNIEnv* env, jobject /* thiz */, jstring files_root_path,
    jstring no_backup_root_path, jint source_parent_kind,
    jstring source_name, jint destination_parent_kind,
    jstring destination_name) {
  std::string files_root, no_backup_root, source, destination;
  if (!ReadJavaString(env, files_root_path, &files_root) ||
      !ReadJavaString(env, no_backup_root_path, &no_backup_root) ||
      !ReadJavaString(env, source_name, &source) ||
      !ReadJavaString(env, destination_name, &destination) ||
      !SafeLeaf(source) || !SafeLeaf(destination) ||
      source_parent_kind < kCanonicalParent || source_parent_kind > kStagingParent ||
      destination_parent_kind < kCanonicalParent ||
      destination_parent_kind > kStagingParent ||
      (source_parent_kind == destination_parent_kind && source == destination)) {
    return MakeRenameResult(env, 1, EINVAL, nullptr, nullptr);
  }

  const int files_fd = open(files_root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (files_fd < 0) return MakeRenameResult(env, 2, errno, nullptr, nullptr);
  const int backup_fd = open(no_backup_root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (backup_fd < 0) {
    const int saved = errno;
    close(files_fd);
    return MakeRenameResult(env, 2, saved, nullptr, nullptr);
  }

  const int source_parent_fd = OpenParent(
      source_parent_kind == kCanonicalParent ? files_fd : backup_fd,
      source_parent_kind);
  const int destination_parent_fd = OpenParent(
      destination_parent_kind == kCanonicalParent ? files_fd : backup_fd,
      destination_parent_kind);
  if (source_parent_fd < 0 || destination_parent_fd < 0) {
    const int saved = errno;
    if (source_parent_fd >= 0) close(source_parent_fd);
    if (destination_parent_fd >= 0) close(destination_parent_fd);
    close(backup_fd);
    close(files_fd);
    return MakeRenameResult(env, 2, saved, nullptr, nullptr);
  }

  struct stat source_parent_stat {}, destination_parent_stat {};
  struct stat source_stat {}, destination_stat {};
  int failure = 0;
  if (fstat(source_parent_fd, &source_parent_stat) != 0 ||
      fstat(destination_parent_fd, &destination_parent_stat) != 0) {
    failure = errno;
  } else if (!S_ISDIR(source_parent_stat.st_mode) ||
             !S_ISDIR(destination_parent_stat.st_mode)) {
    failure = ENOTDIR;
  } else if (source_parent_stat.st_dev != destination_parent_stat.st_dev) {
    failure = EXDEV;
  }

  if (failure == 0 &&
      fstatat(source_parent_fd, source.c_str(), &source_stat,
              AT_SYMLINK_NOFOLLOW) != 0) failure = errno;
  if (failure == 0 && !S_ISDIR(source_stat.st_mode)) failure = ENOTDIR;
  if (failure == 0 &&
      fstatat(destination_parent_fd, destination.c_str(), &destination_stat,
              AT_SYMLINK_NOFOLLOW) == 0) failure = EEXIST;
  else if (failure == 0 && errno != ENOENT) failure = errno;

  if (failure != 0) {
    close(destination_parent_fd);
    close(source_parent_fd);
    close(backup_fd);
    close(files_fd);
    return MakeRenameResult(env, 3, failure, &source_parent_stat,
                            &destination_parent_stat);
  }

  int rename_error = 0;
#if defined(__NR_renameat2)
  if (syscall(__NR_renameat2, source_parent_fd, source.c_str(),
              destination_parent_fd, destination.c_str(),
              kRenameNoReplace) != 0) rename_error = errno;
#else
  rename_error = ENOSYS;
#endif
  if (rename_error != 0) {
    close(destination_parent_fd);
    close(source_parent_fd);
    close(backup_fd);
    close(files_fd);
    return MakeRenameResult(env, 4, rename_error, &source_parent_stat,
                            &destination_parent_stat);
  }

  // A successful namespace mutation is not reported as durable until both
  // affected parent directories have been synced. If either sync fails, the
  // caller must treat the transaction as requiring manual recovery.
  int sync_error = 0;
  if (fsync(source_parent_fd) != 0) sync_error = errno;
  if (destination_parent_fd != source_parent_fd &&
      fsync(destination_parent_fd) != 0 && sync_error == 0) sync_error = errno;

  close(destination_parent_fd);
  close(source_parent_fd);
  close(backup_fd);
  close(files_fd);
  return MakeRenameResult(env, sync_error == 0 ? 0 : 5, sync_error,
                          &source_parent_stat, &destination_parent_stat);
}
