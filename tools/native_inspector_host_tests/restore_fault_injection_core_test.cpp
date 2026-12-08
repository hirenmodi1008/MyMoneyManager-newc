#include <cassert>
#include <cerrno>
#include <cstdio>
#include <string>
#include <vector>

#include "restore_fault_injection_core.h"

using money_manager_restore_faults::AppendDurableRecord;
using money_manager_restore_faults::IoResult;
using money_manager_restore_faults::JournalIo;
using money_manager_restore_faults::PromotionIo;
using money_manager_restore_faults::PromoteNoReplace;

class FakeJournal final : public JournalIo {
 public:
  std::string persisted;
  std::vector<IoResult> writes;
  size_t next_write = 0;
  bool file_sync_ok = true;
  bool directory_sync_ok = true;
  int file_sync_error = EIO;
  int directory_sync_error = ENOSPC;
  int file_sync_calls = 0;
  int directory_sync_calls = 0;

  IoResult Write(const char* bytes, size_t size) override {
    IoResult result = next_write < writes.size()
        ? writes[next_write++] : IoResult{static_cast<long>(size), 0};
    if (result.count > 0) {
      const size_t accepted = static_cast<size_t>(result.count) < size
          ? static_cast<size_t>(result.count) : size;
      persisted.append(bytes, accepted);
    }
    return result;
  }
  bool SyncFile(int* error_number) override {
    ++file_sync_calls;
    if (!file_sync_ok) *error_number = file_sync_error;
    return file_sync_ok;
  }
  bool SyncDirectory(int* error_number) override {
    ++directory_sync_calls;
    if (!directory_sync_ok) *error_number = directory_sync_error;
    return directory_sync_ok;
  }
};

class FakePromotion final : public PromotionIo {
 public:
  bool source_exists = true;
  bool destination_exists = false;
  int fail_at = 0;
  int step = 0;
  std::vector<std::string> trace;

  bool Pass(const char* name, int* error_number) {
    ++step;
    trace.emplace_back(name);
    if (step == fail_at) {
      *error_number = EIO;
      return false;
    }
    return true;
  }
  bool SyncSource(int* e) override { return Pass("sync-source", e); }
  bool CreateDestinationNoReplace(int* e) override {
    if (!Pass("create-destination-exclusive", e)) return false;
    if (destination_exists) { *e = EEXIST; return false; }
    destination_exists = true;
    return true;
  }
  bool SyncDirectory(int* e) override { return Pass("sync-directory", e); }
  bool RemoveSource(int* e) override {
    if (!Pass("remove-source", e)) return false;
    source_exists = false;
    return true;
  }
};

int main() {
  {
    FakeJournal io;
    io.writes = {{2, 0}, {-1, EINTR}, {3, 0}};
    const auto result = AppendDurableRecord(io, "record\n");
    assert(result.ok);
    assert(io.persisted == "record\n");
    assert(io.file_sync_calls == 1);
    assert(io.directory_sync_calls == 1);
    std::puts("PASS: short writes and EINTR are retried before sync");
  }
  {
    FakeJournal io;
    io.writes = {{3, 0}, {-1, ENOSPC}};
    const auto result = AppendDurableRecord(io, "record\n");
    assert(!result.ok && result.error_number == ENOSPC);
    assert(io.persisted == "rec");
    assert(io.file_sync_calls == 0 && io.directory_sync_calls == 0);
    std::puts("PASS: partial write failure preserves tail and skips sync");
  }
  {
    FakeJournal io;
    io.file_sync_ok = false;
    const auto result = AppendDurableRecord(io, "record\n");
    assert(!result.ok && result.error_number == EIO);
    assert(io.persisted == "record\n");
    assert(io.file_sync_calls == 1 && io.directory_sync_calls == 0);
    std::puts("PASS: file fsync failure blocks directory sync success");
  }
  {
    FakeJournal io;
    io.directory_sync_ok = false;
    const auto result = AppendDurableRecord(io, "record\n");
    assert(!result.ok && result.error_number == ENOSPC);
    assert(io.persisted == "record\n");
    assert(io.file_sync_calls == 1 && io.directory_sync_calls == 1);
    std::puts("PASS: directory fsync failure is propagated");
  }
  {
    FakeJournal io;
    const auto result = AppendDurableRecord(io, "missing-newline");
    assert(!result.ok && io.persisted.empty());
    std::puts("PASS: unterminated journal record rejected before write");
  }
  {
    FakeJournal io;
    io.writes = {{0, 0}};
    const auto result = AppendDurableRecord(io, "record\\n");
    assert(!result.ok && result.error_number == EIO);
    assert(io.persisted.empty() && io.file_sync_calls == 0);
    std::puts("PASS: zero-byte write fails closed");
  }
  {
    FakeJournal io;
    io.writes = {{100, 0}};
    const auto result = AppendDurableRecord(io, "record\\n");
    assert(!result.ok && result.error_number == EIO);
    assert(io.persisted == "record\\n" && io.file_sync_calls == 0);
    std::puts("PASS: oversized write count rejected");
  }
  for (int failure = 1; failure <= 5; ++failure) {
    FakePromotion io;
    io.fail_at = failure;
    const auto result = PromoteNoReplace(io);
    assert(!result.ok && result.error_number == EIO);
    if (failure <= 2) {
      assert(io.source_exists && !io.destination_exists);
    } else if (failure == 3 || failure == 4) {
      assert(io.source_exists && io.destination_exists);
    } else {
      assert(!io.source_exists && io.destination_exists);
    }
    std::printf("PASS: promotion interruption after step %d preserves observable state\n", failure);
  }
  {
    FakePromotion io;
    const auto result = PromoteNoReplace(io);
    assert(result.ok && !io.source_exists && io.destination_exists);
    assert(io.trace.size() == 5);
    assert(io.trace[0] == "sync-source");
    assert(io.trace[1] == "create-destination-exclusive");
    assert(io.trace[2] == "sync-directory");
    assert(io.trace[3] == "remove-source");
    assert(io.trace[4] == "sync-directory");
    std::puts("PASS: successful promotion follows required durability ordering");
  }
  {
    FakePromotion io;
    io.destination_exists = true;
    const auto result = PromoteNoReplace(io);
    assert(!result.ok && result.error_number == EEXIST);
    assert(io.source_exists && io.destination_exists);
    std::puts("PASS: existing destination is never replaced");
  }
  return 0;
}
