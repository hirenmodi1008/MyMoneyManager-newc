#include <jni.h>

#include <cerrno>
#include <cstdint>
#include <string>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include "restore_receipts_directory_transaction_core.h"
#include "restore_receipts_inspection_evidence_core.h"

namespace {
using namespace money_manager_receipts_transaction;

bool ReadString(JNIEnv* env, jstring input, std::string* output) {
  if (!input || !output) return false;
  const char* chars = env->GetStringUTFChars(input, nullptr);
  if (!chars) return false;
  output->assign(chars);
  env->ReleaseStringUTFChars(input, chars);
  return true;
}

jstring JavaString(JNIEnv* env, const std::string& value) {
  return env->NewStringUTF(value.c_str());
}

bool ReadEvidence(JNIEnv* env, jlongArray array, Inspection* inspection,
                  int* error) {
  if (!array || !inspection) { if (error) *error = EINVAL; return false; }
  if (env->GetArrayLength(array) !=
      static_cast<jsize>(kAndroidReceiptsInspectionEvidenceSize)) {
    if (error) *error = EINVAL;
    return false;
  }
  jlong values[kAndroidReceiptsInspectionEvidenceSize] = {};
  env->GetLongArrayRegion(array, 0,
      static_cast<jsize>(kAndroidReceiptsInspectionEvidenceSize), values);
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
    if (error) *error = EIO;
    return false;
  }
  long long decoded[kAndroidReceiptsInspectionEvidenceSize] = {};
  for (size_t i = 0; i < kAndroidReceiptsInspectionEvidenceSize; ++i)
    decoded[i] = static_cast<long long>(values[i]);
  if (!DecodeSuccessfulInspectionEvidence(
          decoded, kAndroidReceiptsInspectionEvidenceSize, inspection)) {
    if (error) *error = EINVAL;
    return false;
  }
  if (error) *error = 0;
  return true;
}

bool OpenParents(const std::string& files_root, const std::string& backup_root,
                 int* files_fd, int* backup_fd, int* canonical_fd,
                 int* staging_fd, int* error) {
  *files_fd = open(files_root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (*files_fd < 0) { if (error) *error = errno; return false; }
  *backup_fd = open(backup_root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (*backup_fd < 0) {
    if (error) *error = errno;
    close(*files_fd); *files_fd = -1; return false;
  }
  *canonical_fd = openat(*files_fd, "private_receipts",
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  *staging_fd = openat(*backup_fd, "restore_staging",
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (*canonical_fd < 0 || *staging_fd < 0) {
    if (error) *error = errno;
    if (*canonical_fd >= 0) close(*canonical_fd);
    if (*staging_fd >= 0) close(*staging_fd);
    close(*backup_fd); close(*files_fd);
    *canonical_fd = *staging_fd = *backup_fd = *files_fd = -1;
    return false;
  }
  return true;
}

void CloseParents(int files_fd, int backup_fd, int canonical_fd,
                  int staging_fd) {
  if (staging_fd >= 0) close(staging_fd);
  if (canonical_fd >= 0) close(canonical_fd);
  if (backup_fd >= 0) close(backup_fd);
  if (files_fd >= 0) close(files_fd);
}

class AndroidOperations final : public Operations {
 public:
  AndroidOperations(JNIEnv* env, jobject activity, jint held_fd,
                    const std::string& files_root,
                    const std::string& backup_root,
                    const std::string& journal_name,
                    const Binding& binding)
      : env_(env), activity_(activity), held_fd_(held_fd),
        files_root_(files_root), backup_root_(backup_root),
        journal_name_(journal_name), binding_(binding) {
    jclass cls = env_->GetObjectClass(activity_);
    verify_ = env_->GetMethodID(cls, "nativeVerifyHeldProfileLockDescriptor",
        "(ILjava/lang/String;Ljava/lang/String;)[J");
    inspect_ = env_->GetMethodID(cls,
        "inspectReceiptsDirectoryEntriesDescriptorRelative",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)[J");
    append_ = env_->GetMethodID(cls, "appendDurableJournal",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z");
    rename_ = env_->GetMethodID(cls,
        "renameReceiptsDirectoryNoReplaceWithHeldLock",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;IJJJJJJ)[J");
    env_->DeleteLocalRef(cls);
  }

  bool Ready() const {
    const bool ready = verify_ && inspect_ && append_ && rename_;
    if (env_->ExceptionCheck()) env_->ExceptionClear();
    return ready;
  }

  bool VerifyCallerHeldProfileLock(const Binding&, int* error) override {
    jstring root = JavaString(env_, backup_root_);
    jstring profile = JavaString(env_, binding_.profile_id);
    auto array = static_cast<jlongArray>(
        env_->CallObjectMethod(activity_, verify_, held_fd_, root, profile));
    env_->DeleteLocalRef(root); env_->DeleteLocalRef(profile);
    if (env_->ExceptionCheck()) { env_->ExceptionClear(); if (error) *error = EIO; return false; }
    if (!array || env_->GetArrayLength(array) != 5) {
      if (array) env_->DeleteLocalRef(array);
      if (error) *error = EINVAL;
      return false;
    }
    jlong values[5] = {};
    env_->GetLongArrayRegion(array, 0, 5, values);
    env_->DeleteLocalRef(array);
    const bool ok = !env_->ExceptionCheck() && values[0] == 0 && values[4] == 1;
    if (env_->ExceptionCheck()) env_->ExceptionClear();
    if (error) *error = ok ? 0 : (values[1] > 0 ? static_cast<int>(values[1]) : EBUSY);
    return ok;
  }

  bool Inspect(const Binding&, Inspection* output, int* error) override {
    jstring profile = JavaString(env_, binding_.profile_id);
    jstring original = JavaString(env_, binding_.original_name);
    jstring selected = JavaString(env_, binding_.selected_name);
    auto array = static_cast<jlongArray>(
        env_->CallObjectMethod(activity_, inspect_, profile, original, selected));
    env_->DeleteLocalRef(profile); env_->DeleteLocalRef(original);
    env_->DeleteLocalRef(selected);
    if (env_->ExceptionCheck()) { env_->ExceptionClear(); if (error) *error = EIO; return false; }
    const bool ok = ReadEvidence(env_, array, output, error);
    if (array) env_->DeleteLocalRef(array);
    if (ok) {
      if (!expected_canonical_.valid) {
        expected_canonical_ = output->canonical_parent;
        expected_staging_ = output->staging_parent;
      }
      last_inspection_ = *output;
      has_last_inspection_ = true;
    }
    return ok;
  }

  bool AppendDurableJournal(const Binding&, const JournalTransition& transition,
                            int* error) override {
    // The portable coordinator stores snapshots without delimiters. The
    // Android append API requires each appended record to end with one newline.
    jstring name = JavaString(env_, journal_name_);
    jstring previous = JavaString(env_, transition.expected_previous_snapshot);
    jstring next = JavaString(env_, transition.next_snapshot + "\n");
    const jboolean appended = env_->CallBooleanMethod(
        activity_, append_, name, previous, next);
    env_->DeleteLocalRef(name); env_->DeleteLocalRef(previous);
    env_->DeleteLocalRef(next);
    if (env_->ExceptionCheck()) { env_->ExceptionClear(); if (error) *error = EIO; return false; }
    if (error) *error = appended == JNI_TRUE ? 0 : EIO;
    return appended == JNI_TRUE;
  }

  bool RenameCanonicalToOriginal(const Binding&, int* error) override {
    return Rename(0, last_inspection_.canonical.identity, error);
  }

  bool RenameSelectedToCanonical(const Binding&, int* error) override {
    return Rename(1, last_inspection_.selected.identity, error);
  }

  bool SyncAffectedParents(const Binding&, bool, int* error) override {
    if (!last_rename_durable_) { if (error) *error = EIO; return false; }
    int files_fd = -1, backup_fd = -1, canonical_fd = -1, staging_fd = -1;
    if (!OpenParents(files_root_, backup_root_, &files_fd, &backup_fd,
                     &canonical_fd, &staging_fd, error)) return false;
    struct stat canonical{}, staging{}, canonical_edge{}, staging_edge{};
    int failure = 0;
    if (fstat(canonical_fd, &canonical) != 0 ||
        fstat(staging_fd, &staging) != 0) failure = errno;
    if (failure == 0 &&
        (static_cast<uint64_t>(canonical.st_dev) != expected_canonical_.device ||
         static_cast<uint64_t>(canonical.st_ino) != expected_canonical_.inode ||
         static_cast<uint64_t>(staging.st_dev) != expected_staging_.device ||
         static_cast<uint64_t>(staging.st_ino) != expected_staging_.inode))
      failure = ESTALE;
    if (failure == 0 &&
        (fstatat(files_fd, "private_receipts", &canonical_edge,
                 AT_SYMLINK_NOFOLLOW) != 0 ||
         fstatat(backup_fd, "restore_staging", &staging_edge,
                 AT_SYMLINK_NOFOLLOW) != 0)) failure = errno;
    if (failure == 0 &&
        (!S_ISDIR(canonical_edge.st_mode) || !S_ISDIR(staging_edge.st_mode) ||
         canonical_edge.st_dev != canonical.st_dev ||
         canonical_edge.st_ino != canonical.st_ino ||
         staging_edge.st_dev != staging.st_dev ||
         staging_edge.st_ino != staging.st_ino)) failure = ESTALE;
    if (failure == 0 && fsync(canonical_fd) != 0) failure = errno;
    if (failure == 0 && fsync(staging_fd) != 0) failure = errno;
    CloseParents(files_fd, backup_fd, canonical_fd, staging_fd);
    if (error) *error = failure;
    return failure == 0;
  }

 private:
  bool Rename(jint parent_kind, const Identity& expected_source, int* error) {
    if (!has_last_inspection_ || !expected_source.valid ||
        !expected_canonical_.valid || !expected_staging_.valid) {
      if (error) *error = ESTALE;
      last_rename_durable_ = false;
      return false;
    }
    jstring profile = JavaString(env_, binding_.profile_id);
    jstring transaction = JavaString(env_, binding_.transaction_id);
    jstring original = JavaString(env_, binding_.original_name);
    jstring selected = JavaString(env_, binding_.selected_name);
    auto array = static_cast<jlongArray>(env_->CallObjectMethod(
        activity_, rename_, profile, transaction, original, selected, parent_kind,
        static_cast<jlong>(expected_canonical_.device),
        static_cast<jlong>(expected_canonical_.inode),
        static_cast<jlong>(expected_staging_.device),
        static_cast<jlong>(expected_staging_.inode),
        static_cast<jlong>(expected_source.device),
        static_cast<jlong>(expected_source.inode)));
    env_->DeleteLocalRef(profile); env_->DeleteLocalRef(transaction);
    env_->DeleteLocalRef(original); env_->DeleteLocalRef(selected);
    if (env_->ExceptionCheck()) { env_->ExceptionClear(); if (error) *error = EIO; last_rename_durable_ = false; return false; }
    if (!array || env_->GetArrayLength(array) != 6) {
      if (array) env_->DeleteLocalRef(array);
      if (error) *error = EINVAL;
      last_rename_durable_ = false;
      return false;
    }
    jlong values[6] = {};
    env_->GetLongArrayRegion(array, 0, 6, values);
    env_->DeleteLocalRef(array);
    if (env_->ExceptionCheck()) { env_->ExceptionClear(); if (error) *error = EIO; last_rename_durable_ = false; return false; }
    const bool parents_match =
        values[2] >= 0 && values[3] > 0 && values[4] >= 0 && values[5] > 0 &&
        static_cast<uint64_t>(values[2]) == expected_canonical_.device &&
        static_cast<uint64_t>(values[3]) == expected_canonical_.inode &&
        static_cast<uint64_t>(values[4]) == expected_staging_.device &&
        static_cast<uint64_t>(values[5]) == expected_staging_.inode;
    last_rename_durable_ = values[0] == 0 && parents_match;
    if (error) *error = last_rename_durable_ ? 0 :
        (values[1] > 0 ? static_cast<int>(values[1]) : ESTALE);
    return last_rename_durable_;
  }

  JNIEnv* env_;
  jobject activity_;
  jint held_fd_;
  std::string files_root_, backup_root_, journal_name_;
  Binding binding_;
  jmethodID verify_ = nullptr, inspect_ = nullptr, append_ = nullptr, rename_ = nullptr;
  Identity expected_canonical_{}, expected_staging_{};
  Inspection last_inspection_{};
  bool has_last_inspection_ = false;
  bool last_rename_durable_ = false;
};

jlongArray MakeResult(JNIEnv* env, const Result& result) {
  const jlong values[5] = {
      static_cast<jlong>(result.status),
      static_cast<jlong>(result.error_number),
      static_cast<jlong>(result.last_phase),
      result.mutation_started ? 1 : 0,
      static_cast<jlong>(result.lock_disposition)};
  jlongArray out = env->NewLongArray(5);
  if (out) env->SetLongArrayRegion(out, 0, 5, values);
  return out;
}
}  // namespace

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_hirenmodi1008_mymoneymanager_MainActivity_nativeRunReceiptsDirectoryTransaction(
    JNIEnv* env, jobject activity, jint held_lock_fd,
    jstring files_root_path, jstring no_backup_root_path,
    jstring profile_id, jstring transaction_id, jstring journal_file_name,
    jstring original_name, jstring selected_name,
    jstring intent_previous, jstring intent_next,
    jstring complete_previous, jstring complete_next,
    jstring manual_before_previous, jstring manual_before_next,
    jstring manual_after_previous, jstring manual_after_next) {
  std::string files_root, backup_root, profile, transaction, journal_name, original, selected;
  std::string ip, in, cp, cn, mbp, mbn, map, man;
  if (!ReadString(env, files_root_path, &files_root) ||
      !ReadString(env, no_backup_root_path, &backup_root) ||
      !ReadString(env, profile_id, &profile) ||
      !ReadString(env, transaction_id, &transaction) ||
      !ReadString(env, journal_file_name, &journal_name) ||
      !ReadString(env, original_name, &original) ||
      !ReadString(env, selected_name, &selected) ||
      !ReadString(env, intent_previous, &ip) || !ReadString(env, intent_next, &in) ||
      !ReadString(env, complete_previous, &cp) || !ReadString(env, complete_next, &cn) ||
      !ReadString(env, manual_before_previous, &mbp) || !ReadString(env, manual_before_next, &mbn) ||
      !ReadString(env, manual_after_previous, &map) || !ReadString(env, manual_after_next, &man)) {
    Result invalid{}; invalid.error_number = EINVAL; return MakeResult(env, invalid);
  }

  Binding binding{};
  binding.profile_id = profile; binding.transaction_id = transaction;
  binding.original_name = original; binding.selected_name = selected;
  binding.intent = {JournalPhase::kInstallSelectedReceiptsIntent, ip, in};
  binding.complete = {JournalPhase::kInstallSelectedReceiptsComplete, cp, cn};
  binding.manual_before_intent = {JournalPhase::kManualReview, mbp, mbn};
  binding.manual_after_intent = {JournalPhase::kManualReview, map, man};

  Result invalid{};
  const bool safe_journal_name =
      journal_name.size() > 10 && journal_name.size() <= 130 &&
      journal_name.compare(journal_name.size() - 10, 10, ".txn.jsonl") == 0;
  if (held_lock_fd < 0 || files_root.empty() || files_root.front() != '/' ||
      backup_root.empty() || backup_root.front() != '/' || !safe_journal_name ||
      !ValidBinding(binding))
    { invalid.error_number = EINVAL; return MakeResult(env, invalid); }

  AndroidOperations operations(env, activity, held_lock_fd, files_root,
                               backup_root, journal_name, binding);
  if (!operations.Ready()) { invalid.error_number = EIO; return MakeResult(env, invalid); }
  const Result result = Run(operations, binding);
  return MakeResult(env, result);
}
