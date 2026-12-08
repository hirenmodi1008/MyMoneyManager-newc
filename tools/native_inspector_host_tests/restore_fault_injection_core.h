#ifndef MONEY_MANAGER_RESTORE_FAULT_INJECTION_CORE_H_
#define MONEY_MANAGER_RESTORE_FAULT_INJECTION_CORE_H_

#include <cerrno>
#include <cstddef>
#include <string>

namespace money_manager_restore_faults {

struct IoResult {
  long count;
  int error_number;
};

class JournalIo {
 public:
  virtual ~JournalIo() = default;
  virtual IoResult Write(const char* bytes, size_t size) = 0;
  virtual bool SyncFile(int* error_number) = 0;
  virtual bool SyncDirectory(int* error_number) = 0;
};

struct OperationResult {
  bool ok;
  int error_number;
  size_t bytes_written;
};

// Deliberately preserves a partial tail on failure. The journal decoder must
// reject an incomplete record; this helper never truncates or repairs it.
inline OperationResult AppendDurableRecord(
    JournalIo& io, const std::string& record) {
  OperationResult result{false, EINVAL, 0};
  if (record.empty() || record.back() != '\n') return result;

  while (result.bytes_written < record.size()) {
    const auto remaining = record.size() - result.bytes_written;
    const IoResult write = io.Write(
        record.data() + result.bytes_written, remaining);
    if (write.count < 0) {
      if (write.error_number == EINTR) continue;
      result.error_number = write.error_number == 0 ? EIO : write.error_number;
      return result;
    }
    if (write.count == 0) {
      result.error_number = EIO;
      return result;
    }
    if (static_cast<size_t>(write.count) > remaining) {
      result.error_number = EIO;
      return result;
    }
    result.bytes_written += static_cast<size_t>(write.count);
  }

  int error_number = 0;
  if (!io.SyncFile(&error_number)) {
    result.error_number = error_number == 0 ? EIO : error_number;
    return result;
  }
  if (!io.SyncDirectory(&error_number)) {
    result.error_number = error_number == 0 ? EIO : error_number;
    return result;
  }
  result.ok = true;
  result.error_number = 0;
  return result;
}

class PromotionIo {
 public:
  virtual ~PromotionIo() = default;
  virtual bool SyncSource(int* error_number) = 0;
  virtual bool CreateDestinationNoReplace(int* error_number) = 0;
  virtual bool SyncDirectory(int* error_number) = 0;
  virtual bool RemoveSource(int* error_number) = 0;
};

// This encodes the required ordering, not a claim that either platform
// currently calls this helper. The injected implementation must map each
// operation to its platform-native primitive.
inline OperationResult PromoteNoReplace(PromotionIo& io) {
  int error_number = 0;
  if (!io.SyncSource(&error_number))
    return {false, error_number == 0 ? EIO : error_number, 0};
  if (!io.CreateDestinationNoReplace(&error_number))
    return {false, error_number == 0 ? EIO : error_number, 0};
  if (!io.SyncDirectory(&error_number))
    return {false, error_number == 0 ? EIO : error_number, 0};
  if (!io.RemoveSource(&error_number))
    return {false, error_number == 0 ? EIO : error_number, 0};
  if (!io.SyncDirectory(&error_number))
    return {false, error_number == 0 ? EIO : error_number, 0};
  return {true, 0, 0};
}

}  // namespace money_manager_restore_faults

#endif  // MONEY_MANAGER_RESTORE_FAULT_INJECTION_CORE_H_
