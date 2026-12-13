#include <jni.h>

#include <cerrno>
#include <cstdint>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include "restore_fs_inspector_core.h"
#include "restore_receipts_entry_inspection_core.h"
#include "restore_receipts_tree_inspection_core.h"
#include "restore_lock_identity_core.h"

namespace {

jlongArray MakeResult(JNIEnv* env,
                      const money_manager_restore_fs::InspectionResult& report) {
  const bool has_components = !report.components.empty();
  const auto* terminal = has_components ? &report.components.back() : nullptr;
  const auto* root_evidence = has_components ? &report.components.front() : nullptr;
  const jlong values[12] = {
      static_cast<jlong>(report.status),
      static_cast<jlong>(report.error_number),
      report.has_root_stat ? static_cast<jlong>(report.root_stat.st_dev) : -1,
      report.has_root_stat ? static_cast<jlong>(report.root_stat.st_ino) : -1,
      has_components ? static_cast<jlong>(terminal->child.st_dev) : -1,
      has_components ? static_cast<jlong>(terminal->child.st_ino) : -1,
      has_components ? static_cast<jlong>(terminal->child.st_mode) : 0,
      has_components ? static_cast<jlong>(terminal->entry.st_dev) : -1,
      has_components ? static_cast<jlong>(terminal->entry.st_ino) : -1,
      has_components ? static_cast<jlong>(terminal->entry.st_mode) : 0,
      has_components ? static_cast<jlong>(root_evidence->parent_after.st_dev) : -1,
      has_components ? static_cast<jlong>(root_evidence->parent_after.st_ino) : -1,
  };
  jlongArray result = env->NewLongArray(12);
  if (result != nullptr) env->SetLongArrayRegion(result, 0, 12, values);
  return result;
}

jlongArray MakeLongArray(JNIEnv* env, const jlong* values, jsize count) {
  jlongArray result = env->NewLongArray(count);
  if (result != nullptr) env->SetLongArrayRegion(result, 0, count, values);
  return result;
}

money_manager_restore_fs::InspectionResult ErrorResult(
    money_manager_restore_fs::Status status, int error_number) {
  money_manager_restore_fs::InspectionResult result{};
  result.status = status;
  result.error_number = error_number;
  return result;
}


namespace {

bool SafeGeneratedName(const std::string& value) {
  if (value.empty() || value.size() > 120) return false;
  for (unsigned char ch : value) {
    if (!((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
          (ch >= '0' && ch <= '9') || ch == '_' || ch == '-')) return false;
  }
  return value != "." && value != "..";
}

bool ReadDirectoryEntryAt(int parent_fd, const std::string& name,
                          jlong* kind, jlong* device, jlong* inode,
                          jlong* mode, int* error_number) {
  struct stat before {};
  if (fstatat(parent_fd, name.c_str(), &before, AT_SYMLINK_NOFOLLOW) != 0) {
    if (errno == ENOENT) {
      *kind = 0; *device = -1; *inode = -1; *mode = 0;
      *error_number = 0;
      return true;
    }
    *error_number = errno;
    return false;
  }
  const auto first = money_manager_receipts_entry_inspection::ClassifyNamedEntry(true, before);
  *device = static_cast<jlong>(first.device);
  *inode = static_cast<jlong>(first.inode);
  *mode = static_cast<jlong>(first.mode);
  if (first.kind != money_manager_receipts_entry_inspection::EntryKind::kDirectory) {
    *kind = static_cast<jlong>(first.kind);
    *error_number = 0;
    return true;
  }

  const int child_fd = openat(parent_fd, name.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (child_fd < 0) { *error_number = errno; return false; }
  struct stat opened {};
  struct stat named_after {};
  const bool inspected = fstat(child_fd, &opened) == 0 &&
      fstatat(parent_fd, name.c_str(), &named_after, AT_SYMLINK_NOFOLLOW) == 0;
  const int saved_errno = inspected ? 0 : errno;
  close(child_fd);
  if (!inspected) { *error_number = saved_errno; return false; }
  if (!money_manager_receipts_entry_inspection::OpenedDirectoryMatchesNamedEntry(
          before, opened, named_after)) {
    *error_number = ESTALE;
    return false;
  }
  *kind = static_cast<jlong>(
      money_manager_receipts_entry_inspection::EntryKind::kDirectory);
  *device = static_cast<jlong>(opened.st_dev);
  *inode = static_cast<jlong>(opened.st_ino);
  *mode = static_cast<jlong>(opened.st_mode);
  *error_number = 0;
  return true;
}

jlongArray MakeReceiptsEntriesResult(JNIEnv* env, const jlong values[22]) {
  jlongArray result = env->NewLongArray(22);
  if (result != nullptr) env->SetLongArrayRegion(result, 0, 22, values);
  return result;
}

}  // namespace

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_hirenmodi1008_mymoneymanager_MainActivity_nativeInspectStagingPath(
    JNIEnv* env, jobject /* thiz */, jstring root_path,
    jobjectArray path_components) {
  if (root_path == nullptr || path_components == nullptr) {
    return MakeResult(env, ErrorResult(
        money_manager_restore_fs::Status::kInvalidName, EINVAL));
  }

  const jsize component_count = env->GetArrayLength(path_components);
  if (component_count <= 0 || component_count > 32) {
    return MakeResult(env, ErrorResult(
        money_manager_restore_fs::Status::kInvalidName, EINVAL));
  }

  const char* root_chars = env->GetStringUTFChars(root_path, nullptr);
  if (root_chars == nullptr) return nullptr;
  const std::string root(root_chars);
  env->ReleaseStringUTFChars(root_path, root_chars);
  if (root.empty() || root.front() != '/') {
    return MakeResult(env, ErrorResult(
        money_manager_restore_fs::Status::kInvalidName, EINVAL));
  }

  std::vector<std::string> components;
  components.reserve(static_cast<size_t>(component_count));
  for (jsize index = 0; index < component_count; ++index) {
    auto component = static_cast<jstring>(
        env->GetObjectArrayElement(path_components, index));
    if (component == nullptr) {
      return MakeResult(env, ErrorResult(
          money_manager_restore_fs::Status::kInvalidName, EINVAL));
    }
    const char* chars = env->GetStringUTFChars(component, nullptr);
    if (chars == nullptr) {
      env->DeleteLocalRef(component);
      return nullptr;
    }
    components.emplace_back(chars);
    env->ReleaseStringUTFChars(component, chars);
    env->DeleteLocalRef(component);
  }

  // The root path is derived from MainActivity's private Context helper.
  // Every relative component is revalidated by the native traversal core.
  const int root_fd = open(root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (root_fd < 0) {
    return MakeResult(env, ErrorResult(
        money_manager_restore_fs::Status::kRootOpenFailed, errno));
  }

  const auto report =
      money_manager_restore_fs::InspectDirectoryPathAt(root_fd, components);
  close(root_fd);
  return MakeResult(env, report);
}


extern "C" JNIEXPORT jlongArray JNICALL
Java_com_hirenmodi1008_mymoneymanager_MainActivity_nativeCompareDocumentsDirectoryIdentity(
    JNIEnv* env, jobject /* thiz */, jstring trusted_context_path,
    jstring documents_candidate_path) {
  // Result: status, errno, trusted st_dev, trusted st_ino,
  // candidate st_dev, candidate st_ino, same-object flag, has-comparison flag.
  const jlong failure[8] = {1, EINVAL, -1, -1, -1, -1, 0, 0};
  if (trusted_context_path == nullptr || documents_candidate_path == nullptr) {
    jlongArray result = env->NewLongArray(8);
    if (result != nullptr) env->SetLongArrayRegion(result, 0, 8, failure);
    return result;
  }

  const char* trusted_chars =
      env->GetStringUTFChars(trusted_context_path, nullptr);
  if (trusted_chars == nullptr) return nullptr;
  const char* candidate_chars =
      env->GetStringUTFChars(documents_candidate_path, nullptr);
  if (candidate_chars == nullptr) {
    env->ReleaseStringUTFChars(trusted_context_path, trusted_chars);
    return nullptr;
  }

  const std::string trusted_path(trusted_chars);
  const std::string candidate_path(candidate_chars);
  env->ReleaseStringUTFChars(trusted_context_path, trusted_chars);
  env->ReleaseStringUTFChars(documents_candidate_path, candidate_chars);

  if (trusted_path.empty() || candidate_path.empty() ||
      trusted_path.front() != '/' || candidate_path.front() != '/') {
    jlongArray result = env->NewLongArray(8);
    if (result != nullptr) env->SetLongArrayRegion(result, 0, 8, failure);
    return result;
  }

  const int trusted_fd = open(trusted_path.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (trusted_fd < 0) {
    jlong values[8] = {2, errno, -1, -1, -1, -1, 0, 0};
    jlongArray result = env->NewLongArray(8);
    if (result != nullptr) env->SetLongArrayRegion(result, 0, 8, values);
    return result;
  }

  const int candidate_fd = open(candidate_path.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (candidate_fd < 0) {
    const int saved_errno = errno;
    close(trusted_fd);
    jlong values[8] = {3, saved_errno, -1, -1, -1, -1, 0, 0};
    jlongArray result = env->NewLongArray(8);
    if (result != nullptr) env->SetLongArrayRegion(result, 0, 8, values);
    return result;
  }

  const auto comparison =
      money_manager_restore_fs::CompareDirectoryDescriptorIdentity(
          trusted_fd, candidate_fd);
  const jlong values[8] = {
      static_cast<jlong>(comparison.status),
      static_cast<jlong>(comparison.error_number),
      comparison.has_comparison
          ? static_cast<jlong>(comparison.trusted.st_dev) : -1,
      comparison.has_comparison
          ? static_cast<jlong>(comparison.trusted.st_ino) : -1,
      comparison.has_comparison
          ? static_cast<jlong>(comparison.candidate.st_dev) : -1,
      comparison.has_comparison
          ? static_cast<jlong>(comparison.candidate.st_ino) : -1,
      comparison.same_object ? 1 : 0,
      comparison.has_comparison ? 1 : 0,
  };
  close(candidate_fd);
  close(trusted_fd);
  jlongArray result = env->NewLongArray(8);
  if (result != nullptr) env->SetLongArrayRegion(result, 0, 8, values);
  return result;
}


extern "C" JNIEXPORT jlongArray JNICALL
Java_com_hirenmodi1008_mymoneymanager_MainActivity_nativeInspectReceiptsDirectoryEntries(
    JNIEnv* env, jobject /* thiz */, jstring files_root_path,
    jstring no_backup_root_path, jstring profile_id,
    jstring original_name, jstring selected_name) {
  jlong values[22] = {1, EINVAL, -1, -1, -1, -1, 0,
                      4, -1, -1, 0, 4, -1, -1, 0, 4, -1, -1, 0, 0, 0, 0};
  if (files_root_path == nullptr || no_backup_root_path == nullptr ||
      profile_id == nullptr || original_name == nullptr || selected_name == nullptr) {
    return MakeReceiptsEntriesResult(env, values);
  }
  const auto read_string = [env](jstring input, std::string* output) -> bool {
    const char* chars = env->GetStringUTFChars(input, nullptr);
    if (chars == nullptr) return false;
    output->assign(chars);
    env->ReleaseStringUTFChars(input, chars);
    return true;
  };
  std::string files_path, no_backup_path, profile, original, selected;
  if (!read_string(files_root_path, &files_path) ||
      !read_string(no_backup_root_path, &no_backup_path) ||
      !read_string(profile_id, &profile) ||
      !read_string(original_name, &original) ||
      !read_string(selected_name, &selected)) return nullptr;
  const auto safe_uuid = [](const std::string& v) {
    if (v.size() != 36 || v[8] != '-' || v[13] != '-' ||
        v[18] != '-' || v[23] != '-' || v[14] != '4' ||
        (v[19] != '8' && v[19] != '9' && v[19] != 'a' && v[19] != 'b')) return false;
    for (size_t i = 0; i < v.size(); ++i) {
      if (i == 8 || i == 13 || i == 18 || i == 23) continue;
      if (!((v[i] >= '0' && v[i] <= '9') || (v[i] >= 'a' && v[i] <= 'f'))) return false;
    }
    return true;
  };
  if (files_path.empty() || no_backup_path.empty() || files_path.front() != '/' ||
      no_backup_path.front() != '/' || !safe_uuid(profile) ||
      !SafeGeneratedName(original) || !SafeGeneratedName(selected) ||
      original == profile || original == selected || profile == selected) {
    return MakeReceiptsEntriesResult(env, values);
  }

  const int files_fd = open(files_path.c_str(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (files_fd < 0) { values[1] = errno; return MakeReceiptsEntriesResult(env, values); }
  const int backup_fd = open(no_backup_path.c_str(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (backup_fd < 0) {
    values[0] = 2; values[1] = errno; close(files_fd);
    return MakeReceiptsEntriesResult(env, values);
  }
  const int canonical_parent_fd = openat(files_fd, "private_receipts",
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  const int staging_parent_fd = openat(backup_fd, "restore_staging",
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (canonical_parent_fd < 0 || staging_parent_fd < 0) {
    values[0] = 3; values[1] = errno;
    if (canonical_parent_fd >= 0) close(canonical_parent_fd);
    if (staging_parent_fd >= 0) close(staging_parent_fd);
    close(backup_fd); close(files_fd);
    return MakeReceiptsEntriesResult(env, values);
  }

  struct stat cp_before {}, sp_before {}, cp_after {}, sp_after {};
  struct stat cp_edge_before {}, sp_edge_before {}, cp_edge_after {}, sp_edge_after {};
  int failure = 0;
  if (fstatat(files_fd, "private_receipts", &cp_edge_before, AT_SYMLINK_NOFOLLOW) != 0 ||
      fstatat(backup_fd, "restore_staging", &sp_edge_before, AT_SYMLINK_NOFOLLOW) != 0 ||
      fstat(canonical_parent_fd, &cp_before) != 0 ||
      fstat(staging_parent_fd, &sp_before) != 0) failure = errno;
  if (failure == 0 &&
      (!S_ISDIR(cp_edge_before.st_mode) || !S_ISDIR(sp_edge_before.st_mode) ||
       cp_edge_before.st_dev != cp_before.st_dev || cp_edge_before.st_ino != cp_before.st_ino ||
       sp_edge_before.st_dev != sp_before.st_dev || sp_edge_before.st_ino != sp_before.st_ino)) failure = ESTALE;
  if (failure == 0) {
    values[2] = static_cast<jlong>(cp_before.st_dev);
    values[3] = static_cast<jlong>(cp_before.st_ino);
    values[4] = static_cast<jlong>(sp_before.st_dev);
    values[5] = static_cast<jlong>(sp_before.st_ino);
    values[6] = cp_before.st_dev == sp_before.st_dev ? 1 : 0;
    if (!S_ISDIR(cp_before.st_mode) || !S_ISDIR(sp_before.st_mode)) failure = ENOTDIR;
  }
  if (failure == 0 &&
      (!ReadDirectoryEntryAt(canonical_parent_fd, profile, &values[7], &values[8],
                             &values[9], &values[10], &failure) ||
       !ReadDirectoryEntryAt(canonical_parent_fd, original, &values[11], &values[12],
                             &values[13], &values[14], &failure) ||
       !ReadDirectoryEntryAt(staging_parent_fd, selected, &values[15], &values[16],
                             &values[17], &values[18], &failure))) {
    // Read-only inspection failed; preserve the exact errno.
  }
  if (failure == 0 &&
      (fstat(canonical_parent_fd, &cp_after) != 0 ||
       fstat(staging_parent_fd, &sp_after) != 0 ||
       fstatat(files_fd, "private_receipts", &cp_edge_after, AT_SYMLINK_NOFOLLOW) != 0 ||
       fstatat(backup_fd, "restore_staging", &sp_edge_after, AT_SYMLINK_NOFOLLOW) != 0)) failure = errno;
  if (failure == 0 &&
      (cp_before.st_dev != cp_after.st_dev || cp_before.st_ino != cp_after.st_ino ||
       sp_before.st_dev != sp_after.st_dev || sp_before.st_ino != sp_after.st_ino ||
       !S_ISDIR(cp_edge_after.st_mode) || !S_ISDIR(sp_edge_after.st_mode) ||
       cp_edge_after.st_dev != cp_after.st_dev || cp_edge_after.st_ino != cp_after.st_ino ||
       sp_edge_after.st_dev != sp_after.st_dev || sp_edge_after.st_ino != sp_after.st_ino)) failure = ESTALE;

  // Re-read all three named entries, including expected-missing and non-directory
  // entries, so an insertion or replacement during the first pass is detected.
  if (failure == 0) {
    jlong second_pass[12] = {};
    if (!ReadDirectoryEntryAt(canonical_parent_fd, profile, &second_pass[0],
                              &second_pass[1], &second_pass[2], &second_pass[3], &failure) ||
        !ReadDirectoryEntryAt(canonical_parent_fd, original, &second_pass[4],
                              &second_pass[5], &second_pass[6], &second_pass[7], &failure) ||
        !ReadDirectoryEntryAt(staging_parent_fd, selected, &second_pass[8],
                              &second_pass[9], &second_pass[10], &second_pass[11], &failure)) {
      // The second observation failed; do not return a complete inspection.
    } else {
      using money_manager_receipts_entry_inspection::DecodeObservation;
      using money_manager_receipts_entry_inspection::SameObservation;
      const bool canonical_stable = SameObservation(
          DecodeObservation(values[7], values[8], values[9], values[10]),
          DecodeObservation(second_pass[0], second_pass[1], second_pass[2], second_pass[3]));
      const bool original_stable = SameObservation(
          DecodeObservation(values[11], values[12], values[13], values[14]),
          DecodeObservation(second_pass[4], second_pass[5], second_pass[6], second_pass[7]));
      const bool selected_stable = SameObservation(
          DecodeObservation(values[15], values[16], values[17], values[18]),
          DecodeObservation(second_pass[8], second_pass[9], second_pass[10], second_pass[11]));
      if (!canonical_stable || !original_stable || !selected_stable) failure = ESTALE;
    }
  }
  // Inspect every present generation recursively. Missing generations are
  // permitted for crash-state classification; links and special files fail closed.
  if (failure == 0) {
    const auto canonical_tree =
        money_manager_receipts_tree_inspection::InspectTreeAt(canonical_parent_fd, profile);
    const auto original_tree =
        money_manager_receipts_tree_inspection::InspectTreeAt(canonical_parent_fd, original);
    const auto selected_tree =
        money_manager_receipts_tree_inspection::InspectTreeAt(staging_parent_fd, selected);
    if (!canonical_tree.safe || !original_tree.safe || !selected_tree.safe) {
      failure = canonical_tree.error_number != 0 ? canonical_tree.error_number :
          (original_tree.error_number != 0 ? original_tree.error_number :
           (selected_tree.error_number != 0 ? selected_tree.error_number : EINVAL));
    } else {
      values[21] = 1;
    }
  }
  // Final parent and namespace-edge revalidation occurs after the second
  // entry pass, so the returned evidence is not based on stale parent names.
  if (failure == 0 &&
      (fstat(canonical_parent_fd, &cp_after) != 0 ||
       fstat(staging_parent_fd, &sp_after) != 0 ||
       fstatat(files_fd, "private_receipts", &cp_edge_after, AT_SYMLINK_NOFOLLOW) != 0 ||
       fstatat(backup_fd, "restore_staging", &sp_edge_after, AT_SYMLINK_NOFOLLOW) != 0)) failure = errno;
  if (failure == 0 &&
      (cp_before.st_dev != cp_after.st_dev || cp_before.st_ino != cp_after.st_ino ||
       sp_before.st_dev != sp_after.st_dev || sp_before.st_ino != sp_after.st_ino ||
       !S_ISDIR(cp_edge_after.st_mode) || !S_ISDIR(sp_edge_after.st_mode) ||
       cp_edge_after.st_dev != cp_after.st_dev || cp_edge_after.st_ino != cp_after.st_ino ||
       sp_edge_after.st_dev != sp_after.st_dev || sp_edge_after.st_ino != sp_after.st_ino)) failure = ESTALE;
  values[19] = failure == 0 ? 1 : 0;
  values[20] = failure == 0 ? 1 : 0;
  if (failure != 0) values[21] = 0;
  values[0] = failure == 0 ? 0 : 4;
  values[1] = failure;
  close(staging_parent_fd); close(canonical_parent_fd);
  close(backup_fd); close(files_fd);
  return MakeReceiptsEntriesResult(env, values);
}

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_hirenmodi1008_mymoneymanager_MainActivity_nativeVerifyHeldProfileLockDescriptor(
    JNIEnv* env, jobject /* thiz */, jobject descriptor,
    jstring no_backup_root_path, jstring profile_id) {
  jlong values[5] = {1, EINVAL, 0, 0, 0};
  if (descriptor == nullptr || no_backup_root_path == nullptr || profile_id == nullptr) {
    return MakeLongArray(env, values, 5);
  }
  jclass descriptor_class = env->GetObjectClass(descriptor);
  if (descriptor_class == nullptr) return nullptr;
  jfieldID fd_field = env->GetFieldID(descriptor_class, "descriptor", "I");
  if (fd_field == nullptr || env->ExceptionCheck()) {
    env->ExceptionClear();
    fd_field = env->GetFieldID(descriptor_class, "fd", "I");
  }
  if (fd_field == nullptr || env->ExceptionCheck()) {
    env->ExceptionClear();
    return MakeLongArray(env, values, 5);
  }
  const jint held_fd = env->GetIntField(descriptor, fd_field);
  if (held_fd < 0) return MakeLongArray(env, values, 5);

  const char* root_chars = env->GetStringUTFChars(no_backup_root_path, nullptr);
  const char* profile_chars = env->GetStringUTFChars(profile_id, nullptr);
  if (root_chars == nullptr || profile_chars == nullptr) {
    if (root_chars != nullptr) env->ReleaseStringUTFChars(no_backup_root_path, root_chars);
    if (profile_chars != nullptr) env->ReleaseStringUTFChars(profile_id, profile_chars);
    return nullptr;
  }
  const std::string root(root_chars), profile(profile_chars);
  env->ReleaseStringUTFChars(no_backup_root_path, root_chars);
  env->ReleaseStringUTFChars(profile_id, profile_chars);
  const auto safe_uuid = [](const std::string& v) {
    if (v.size() != 36 || v[8] != '-' || v[13] != '-' ||
        v[18] != '-' || v[23] != '-' || v[14] != '4' ||
        (v[19] != '8' && v[19] != '9' && v[19] != 'a' && v[19] != 'b')) return false;
    for (size_t i = 0; i < v.size(); ++i) {
      if (i == 8 || i == 13 || i == 18 || i == 23) continue;
      if (!((v[i] >= '0' && v[i] <= '9') || (v[i] >= 'a' && v[i] <= 'f'))) return false;
    }
    return true;
  };
  if (root.empty() || root.front() != '/' || !safe_uuid(profile)) {
    return MakeLongArray(env, values, 5);
  }

  struct stat held_stat {}, named_stat {};
  if (fstat(held_fd, &held_stat) != 0) {
    values[1] = errno;
    return MakeLongArray(env, values, 5);
  }
  if (!money_manager_restore_lock_identity::IsRegularFile(held_stat)) {
    values[1] = EINVAL;
    return MakeLongArray(env, values, 5);
  }
  values[2] = static_cast<jlong>(held_stat.st_dev);
  values[3] = static_cast<jlong>(held_stat.st_ino);

  const int root_fd = open(root.c_str(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (root_fd < 0) {
    values[1] = errno;
    return MakeLongArray(env, values, 5);
  }
  const int staging_fd = openat(root_fd, "restore_staging",
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (staging_fd < 0) {
    values[1] = errno;
    close(root_fd);
    return MakeLongArray(env, values, 5);
  }
  const std::string lock_name = "profile_" + profile + ".transaction.lock";
  const int named_fd = openat(staging_fd, lock_name.c_str(),
      O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
  if (named_fd < 0) {
    values[1] = errno;
  } else if (fstat(named_fd, &named_stat) != 0) {
    values[1] = errno;
  } else if (!money_manager_restore_lock_identity::IsRegularFile(named_stat)) {
    values[1] = EINVAL;
  } else if (!money_manager_restore_lock_identity::SameRegularFileIdentity(
                 held_stat, named_stat)) {
    values[1] = ESTALE;
  } else {
    struct stat edge_stat {};
    if (fstatat(staging_fd, lock_name.c_str(), &edge_stat, AT_SYMLINK_NOFOLLOW) != 0) {
      values[1] = errno;
    } else if (!S_ISREG(edge_stat.st_mode) ||
               edge_stat.st_dev != named_stat.st_dev ||
               edge_stat.st_ino != named_stat.st_ino) {
      values[1] = ESTALE;
    } else {
      values[0] = 0;
      values[1] = 0;
      values[4] = 1;
    }
  }
  if (named_fd >= 0) close(named_fd);
  close(staging_fd);
  close(root_fd);
  return MakeLongArray(env, values, 5);
}
