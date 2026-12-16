#include <jni.h>

#include <cerrno>
#include <cstdint>
#include <string>

#include <fcntl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

#include "restore_lock_identity_core.h"
#include "restore_receipts_rename_preflight_core.h"

namespace {
constexpr jint kCanonicalParent = 0;
constexpr jint kStagingParent = 1;
constexpr unsigned int kRenameNoReplace = 1U;

jlongArray Result(JNIEnv* env, jlong status, int error_number,
                  const struct stat* canonical_parent,
                  const struct stat* staging_parent) {
  const jlong values[6] = {
      status, static_cast<jlong>(error_number),
      canonical_parent ? static_cast<jlong>(canonical_parent->st_dev) : -1,
      canonical_parent ? static_cast<jlong>(canonical_parent->st_ino) : -1,
      staging_parent ? static_cast<jlong>(staging_parent->st_dev) : -1,
      staging_parent ? static_cast<jlong>(staging_parent->st_ino) : -1};
  jlongArray out = env->NewLongArray(6);
  if (out) env->SetLongArrayRegion(out, 0, 6, values);
  return out;
}

bool ReadString(JNIEnv* env, jstring input, std::string* output) {
  if (!input || !output) return false;
  const char* chars = env->GetStringUTFChars(input, nullptr);
  if (!chars) return false;
  output->assign(chars);
  env->ReleaseStringUTFChars(input, chars);
  return true;
}

bool SafeLeaf(const std::string& value) {
  if (value.empty() || value.size() > 120 || value == "." || value == "..") return false;
  for (unsigned char c : value) {
    if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
          (c >= '0' && c <= '9') || c == '_' || c == '-')) return false;
  }
  return true;
}

bool SafeUuid(const std::string& value) {
  if (value.size() != 36 || value[8] != '-' || value[13] != '-' ||
      value[18] != '-' || value[23] != '-' || value[14] != '4' ||
      (value[19] != '8' && value[19] != '9' &&
       value[19] != 'a' && value[19] != 'b')) return false;
  for (size_t i = 0; i < value.size(); ++i) {
    if (i == 8 || i == 13 || i == 18 || i == 23) continue;
    const char c = value[i];
    if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) return false;
  }
  return true;
}

int OpenDirAt(int root_fd, const char* name) {
  return openat(root_fd, name, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
}
}  // namespace

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_hirenmodi1008_mymoneymanager_MainActivity_nativeRenameReceiptsDirectoryNoReplace(
    JNIEnv* env, jobject, jint held_lock_fd,
    jstring files_root_path, jstring no_backup_root_path, jstring profile_id,
    jstring original_name, jstring selected_name,
    jint source_parent_kind, jstring source_name,
    jint destination_parent_kind, jstring destination_name,
    jlong expected_canonical_device, jlong expected_canonical_inode,
    jlong expected_staging_device, jlong expected_staging_inode,
    jlong expected_source_device, jlong expected_source_inode) {
  std::string files_root, backup_root, profile, original, selected, source, destination;
  if (held_lock_fd < 0 ||
      !ReadString(env, files_root_path, &files_root) ||
      !ReadString(env, no_backup_root_path, &backup_root) ||
      !ReadString(env, profile_id, &profile) ||
      !ReadString(env, original_name, &original) ||
      !ReadString(env, selected_name, &selected) ||
      !ReadString(env, source_name, &source) ||
      !ReadString(env, destination_name, &destination) ||
      files_root.empty() || files_root.front() != '/' ||
      backup_root.empty() || backup_root.front() != '/' ||
      !SafeUuid(profile) || !SafeLeaf(original) || !SafeLeaf(selected) ||
      !SafeLeaf(source) || !SafeLeaf(destination) ||
      original == profile || selected == profile || original == selected ||
      source_parent_kind < kCanonicalParent || source_parent_kind > kStagingParent ||
      destination_parent_kind != kCanonicalParent ||
      expected_canonical_device < 0 || expected_canonical_inode <= 0 ||
      expected_staging_device < 0 || expected_staging_inode <= 0 ||
      expected_source_device < 0 || expected_source_inode <= 0) {
    return Result(env, 1, EINVAL, nullptr, nullptr);
  }

  // Only the two intended C/O/S edges are legal. No arbitrary leaf rename.
  const bool preserve_old =
      source_parent_kind == kCanonicalParent && source == profile &&
      destination == original;
  const bool promote_selected =
      source_parent_kind == kStagingParent && source == selected &&
      destination == profile;
  if ((!preserve_old && !promote_selected) ||
      (preserve_old && destination_parent_kind != kCanonicalParent)) {
    return Result(env, 1, EINVAL, nullptr, nullptr);
  }

  const int files_fd = open(files_root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (files_fd < 0) return Result(env, 2, errno, nullptr, nullptr);
  const int backup_fd = open(backup_root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (backup_fd < 0) {
    const int saved = errno; close(files_fd);
    return Result(env, 2, saved, nullptr, nullptr);
  }
  const int canonical_fd = OpenDirAt(files_fd, "private_receipts");
  const int staging_fd = OpenDirAt(backup_fd, "restore_staging");
  if (canonical_fd < 0 || staging_fd < 0) {
    const int saved = errno;
    if (canonical_fd >= 0) close(canonical_fd);
    if (staging_fd >= 0) close(staging_fd);
    close(backup_fd); close(files_fd);
    return Result(env, 2, saved, nullptr, nullptr);
  }

  struct stat canonical_stat{}, staging_stat{}, held_stat{}, lock_stat{}, lock_edge{};
  int failure = 0;
  if (fstat(canonical_fd, &canonical_stat) != 0 ||
      fstat(staging_fd, &staging_stat) != 0) failure = errno;
  if (failure == 0 &&
      !money_manager_receipts_rename_preflight::ParentPairMatches(
          canonical_stat, staging_stat,
          static_cast<uint64_t>(expected_canonical_device),
          static_cast<uint64_t>(expected_canonical_inode),
          static_cast<uint64_t>(expected_staging_device),
          static_cast<uint64_t>(expected_staging_inode))) failure = ESTALE;
  struct stat canonical_edge{}, staging_edge{};
  if (failure == 0 &&
      (fstatat(files_fd, "private_receipts", &canonical_edge,
               AT_SYMLINK_NOFOLLOW) != 0 ||
       fstatat(backup_fd, "restore_staging", &staging_edge,
               AT_SYMLINK_NOFOLLOW) != 0)) failure = errno;
  if (failure == 0 &&
      (!money_manager_receipts_rename_preflight::NamespaceEdgeMatches(
           canonical_stat, canonical_edge) ||
       !money_manager_receipts_rename_preflight::NamespaceEdgeMatches(
           staging_stat, staging_edge))) failure = ESTALE;

  // Verify the exact descriptor passed by the lock-owning Kotlin scope, and
  // verify its named namespace edge again inside this JNI operation.
  const std::string lock_name = "profile_" + profile + ".transaction.lock";
  int lock_fd = -1;
  if (failure == 0 && fstat(held_lock_fd, &held_stat) != 0) failure = errno;
  if (failure == 0 && !money_manager_restore_lock_identity::IsRegularFile(held_stat))
    failure = EINVAL;
  if (failure == 0) {
    lock_fd = openat(staging_fd, lock_name.c_str(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    if (lock_fd < 0) failure = errno;
  }
  if (failure == 0 && fstat(lock_fd, &lock_stat) != 0) failure = errno;
  if (failure == 0 &&
      !money_manager_restore_lock_identity::SameRegularFileIdentity(held_stat, lock_stat))
    failure = ESTALE;
  if (failure == 0 &&
      (fstatat(staging_fd, lock_name.c_str(), &lock_edge, AT_SYMLINK_NOFOLLOW) != 0 ||
       !S_ISREG(lock_edge.st_mode) || lock_edge.st_dev != lock_stat.st_dev ||
       lock_edge.st_ino != lock_stat.st_ino)) failure = ESTALE;

  const int source_parent_fd = source_parent_kind == kCanonicalParent
      ? canonical_fd : staging_fd;
  const int destination_parent_fd = canonical_fd;
  struct stat source_stat{}, destination_stat{};
  if (failure == 0 &&
      fstatat(source_parent_fd, source.c_str(), &source_stat, AT_SYMLINK_NOFOLLOW) != 0)
    failure = errno;
  if (failure == 0 &&
      !money_manager_receipts_rename_preflight::SourceMatches(
          source_stat, static_cast<uint64_t>(expected_source_device),
          static_cast<uint64_t>(expected_source_inode))) failure = ESTALE;
  if (failure == 0 &&
      fstatat(destination_parent_fd, destination.c_str(), &destination_stat,
              AT_SYMLINK_NOFOLLOW) == 0) failure = EEXIST;
  else if (failure == 0 && errno != ENOENT) failure = errno;

  // Revalidate both fixed parent namespace edges and the lock path directly
  // before mutation, after the source and destination observations.
  if (failure == 0 &&
      (fstatat(files_fd, "private_receipts", &canonical_edge,
               AT_SYMLINK_NOFOLLOW) != 0 ||
       fstatat(backup_fd, "restore_staging", &staging_edge,
               AT_SYMLINK_NOFOLLOW) != 0)) failure = errno;
  if (failure == 0 &&
      (!money_manager_receipts_rename_preflight::NamespaceEdgeMatches(
           canonical_stat, canonical_edge) ||
       !money_manager_receipts_rename_preflight::NamespaceEdgeMatches(
           staging_stat, staging_edge))) failure = ESTALE;
  if (failure == 0 &&
      (fstatat(staging_fd, lock_name.c_str(), &lock_edge,
               AT_SYMLINK_NOFOLLOW) != 0 ||
       !S_ISREG(lock_edge.st_mode) || lock_edge.st_dev != held_stat.st_dev ||
       lock_edge.st_ino != held_stat.st_ino)) failure = ESTALE;

  if (failure == 0) {
#if defined(__NR_renameat2)
    if (syscall(__NR_renameat2, source_parent_fd, source.c_str(),
                destination_parent_fd, destination.c_str(),
                kRenameNoReplace) != 0) failure = errno;
#else
    failure = ENOSYS;
#endif
  }

  // On a successful rename, sync both namespace parents before reporting
  // durable success. A sync failure is reported as post-mutation uncertainty.
  bool renamed = failure == 0;
  int sync_error = 0;
  if (renamed && fsync(source_parent_fd) != 0) sync_error = errno;
  if (renamed && fsync(destination_parent_fd) != 0 && sync_error == 0)
    sync_error = errno;

  if (lock_fd >= 0) close(lock_fd);
  close(staging_fd); close(canonical_fd); close(backup_fd); close(files_fd);
  if (sync_error != 0) failure = sync_error;
  return Result(env, failure == 0 ? 0 : (renamed ? 5 : 3), failure,
                &canonical_stat, &staging_stat);
}
