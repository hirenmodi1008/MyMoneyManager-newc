#include <cassert>
#include <cerrno>
#include <cstdio>
#include <initializer_list>
#include <string>

#include "restore_rename_no_replace_core.h"

using namespace money_manager_restore_rename;

class FakeRenameAt2 final : public RenameAt2 {
 public:
  bool succeeds = true;
  int error = 0;
  int calls = 0;
  unsigned int received_flags = 0;
  std::string source;
  std::string destination;

  bool Invoke(int source_parent_fd, const char* source_name,
              int destination_parent_fd, const char* destination_name,
              unsigned int flags, int* error_number) override {
    ++calls;
    assert(source_parent_fd == 10);
    assert(destination_parent_fd == 20);
    source = source_name;
    destination = destination_name;
    received_flags = flags;
    if (!succeeds) *error_number = error;
    return succeeds;
  }
};

int main() {
  {
    FakeRenameAt2 operation;
    const auto result = RenameDirectoryNoReplace(
        operation, 10, "selected", 20, "canonical");
    assert(result.ok && result.error_number == 0);
    assert(operation.calls == 1);
    assert(operation.received_flags == kRenameNoReplace);
    assert(operation.source == "selected" && operation.destination == "canonical");
    std::puts("PASS: directory rename requests RENAME_NOREPLACE exactly once");
  }
  {
    FakeRenameAt2 operation;
    operation.succeeds = false;
    operation.error = EEXIST;
    const auto result = RenameDirectoryNoReplace(
        operation, 10, "selected", 20, "canonical");
    assert(!result.ok && result.error_number == EEXIST);
    assert(operation.calls == 1);
    std::puts("PASS: existing destination error propagates without fallback");
  }
  {
    for (int unsupported : {ENOSYS, EINVAL, EOPNOTSUPP}) {
      FakeRenameAt2 operation;
      operation.succeeds = false;
      operation.error = unsupported;
      const auto result = RenameDirectoryNoReplace(
          operation, 10, "selected", 20, "canonical");
      assert(!result.ok && result.error_number == unsupported);
      assert(operation.calls == 1);
    }
    std::puts("PASS: unsupported renameat2 fails closed without fallback");
  }
  {
    FakeRenameAt2 operation;
    assert(!RenameDirectoryNoReplace(operation, -1, "selected", 20, "canonical").ok);
    assert(!RenameDirectoryNoReplace(operation, 10, "../selected", 20, "canonical").ok);
    assert(!RenameDirectoryNoReplace(operation, 10, "selected", 20, "a/b").ok);
    assert(!RenameDirectoryNoReplace(operation, 10, ".", 20, "canonical").ok);
    assert(operation.calls == 0);
    std::puts("PASS: invalid descriptors and non-leaf names rejected before syscall");
  }
  return 0;
}
