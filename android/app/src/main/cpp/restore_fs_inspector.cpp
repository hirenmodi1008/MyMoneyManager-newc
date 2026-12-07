#include <jni.h>

#include <cerrno>
#include <cstdint>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include "restore_fs_inspector_core.h"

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

money_manager_restore_fs::InspectionResult ErrorResult(
    money_manager_restore_fs::Status status, int error_number) {
  money_manager_restore_fs::InspectionResult result{};
  result.status = status;
  result.error_number = error_number;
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
