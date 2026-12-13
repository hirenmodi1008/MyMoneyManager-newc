#include <cassert>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <sys/stat.h>
#include <unistd.h>
#include <fcntl.h>
#include "../../android/app/src/main/cpp/restore_receipts_tree_inspection_core.h"
using namespace money_manager_receipts_tree_inspection;

static bool g_fail_root_open = false;
static bool g_fail_root_stat = false;
static bool g_fail_nested_open = false;
static bool g_fail_directory_read = false;
static bool g_fail_descriptor_close = false;
static int g_descriptor_close_error = EIO;
static bool g_replace_nested_directory = false;
static int g_nested_stat_calls = 0;
static int g_receipt_stat_calls = 0;
static bool g_fail_second_receipt_stat = false;
static bool g_fail_final_root_stat = false;
static int g_root_stat_calls = 0;
static bool g_fail_nested_stat = false;
static int g_fd_stat_calls = 0;
static bool g_fail_nested_fd_stat = false;
static bool g_replace_receipt_with_fifo = false;
static bool g_fail_directory_close = false;
static int g_fail_directory_close_on_call = 0;
static int g_directory_close_error = EIO;
static int g_directory_close_calls = 0;
static bool g_fail_directory_open = false;
static int g_descriptor_close_calls = 0;
static bool g_remove_nested_before_open = false;
static bool g_symlink_nested_before_open = false;
static bool g_mutate_root_snapshot = false;
static int g_root_stream_count = 0;
static ino_t g_root_inode = 0;
static dev_t g_root_device = 0;
static bool g_add_entry_between_snapshots = false;
static bool g_remove_entry_between_snapshots = false;
static int InjectOpenAt(int fd, const char* path, int flags) {
 if (g_fail_root_open && std::string(path) == "tree") { errno = EACCES; return -1; }
 if (g_fail_nested_open && std::string(path) == "nested") { errno = EACCES; return -1; }
 if (g_remove_nested_before_open && std::string(path) == "nested") {
   assert(renameat(fd, "nested", fd, "nested.gone") == 0);
   g_remove_nested_before_open = false;
 }
 if (g_symlink_nested_before_open && std::string(path) == "nested") {
   assert(renameat(fd, "nested", fd, "nested.gone") == 0);
   assert(symlinkat("../", fd, "nested") == 0);
   g_symlink_nested_before_open = false;
 }
 if (g_replace_receipt_with_fifo && std::string(path) == "receipt.db") {
   assert(unlinkat(fd, path, 0) == 0);
   assert(mkfifoat(fd, path, 0600) == 0);
   g_replace_receipt_with_fifo = false;
 }
 return DefaultOpenAt(fd, path, flags);
}
static int InjectStatAt(int fd, const char* path, struct stat* value, int flags) {
 if (g_fail_root_stat && std::string(path) == "tree") { errno = EIO; return -1; }
 if (g_fail_final_root_stat && std::string(path) == "tree" &&
     ++g_root_stat_calls == 3) { errno = EIO; return -1; }
 // The receipt is observed once in the first directory snapshot, then once
 // during opened-file identity validation, and then in the second snapshot.
 // Inject on call three so this test reaches the second-snapshot cleanup path.
 if (g_fail_second_receipt_stat && std::string(path) == "receipt.db" &&
     ++g_receipt_stat_calls == 3) { errno = EIO; return -1; }
 if (g_fail_nested_stat && std::string(path) == "nested" &&
     ++g_nested_stat_calls == 2) { errno = EIO; return -1; }
 if (g_replace_nested_directory && std::string(path) == "nested" &&
     ++g_nested_stat_calls == 3) {
   assert(renameat(fd, "nested", fd, "nested.old") == 0);
   assert(mkdirat(fd, "nested", 0700) == 0);
 }
 return ::fstatat(fd, path, value, flags);
}
static int InjectStatFd(int fd, struct stat* value) {
 ++g_fd_stat_calls;
 if (g_fail_nested_fd_stat && g_fd_stat_calls == 2) { errno = EIO; return -1; }
 return ::fstat(fd, value);
}

static DIR* InjectDirectoryOpen(int fd) {
 struct stat current {};
 if (g_mutate_root_snapshot && ::fstat(fd, &current) == 0 &&
     current.st_dev == g_root_device && current.st_ino == g_root_inode && ++g_root_stream_count == 2) {
   if (g_add_entry_between_snapshots) {
     int created = openat(fd, "late.entry", O_CREAT|O_WRONLY|O_EXCL|O_CLOEXEC, 0600);
     assert(created >= 0); ::close(created);
     g_add_entry_between_snapshots = false;
   } else if (g_remove_entry_between_snapshots) {
     assert(unlinkat(fd, "receipt.db", 0) == 0);
     g_remove_entry_between_snapshots = false;
   }
 }
 return ::fdopendir(fd);
}
static DIR* InjectDirectoryOpenFailure(int) {
 if (g_fail_directory_open) { errno = EMFILE; return nullptr; }
 errno = EINVAL;
 return nullptr;
}
static dirent* InjectDirRead(DIR* stream) {
 if (g_fail_directory_read) { errno = EIO; return nullptr; }
 return ::readdir(stream);
}
static int InjectDirectoryClose(DIR* stream) {
 ++g_directory_close_calls;
 const int result = ::closedir(stream);
 if (g_fail_directory_close ||
     (g_fail_directory_close_on_call > 0 &&
      g_directory_close_calls == g_fail_directory_close_on_call)) {
   errno = g_directory_close_error;
   return -1;
 }
 return result;
}
static int InjectDescriptorClose(int fd) {
 ++g_descriptor_close_calls;
 const int result = ::close(fd);
 if (g_fail_descriptor_close) { errno = g_descriptor_close_error; return -1; }
 return result;
}
int main() {
 char pattern[]="/tmp/mmm-receipts-tree-XXXXXX";
 char* base=mkdtemp(pattern); assert(base!=nullptr);
 std::string root(base), parent=root+"/parent", tree=parent+"/tree";
 assert(mkdir(parent.c_str(),0700)==0);
 assert(mkdir(tree.c_str(),0700)==0);
 int pfd=open(parent.c_str(),O_RDONLY|O_DIRECTORY|O_CLOEXEC); assert(pfd>=0);
 int tfd=open(tree.c_str(),O_RDONLY|O_DIRECTORY|O_CLOEXEC); assert(tfd>=0);
 int f=openat(tfd,"receipt.db",O_CREAT|O_WRONLY|O_EXCL|O_CLOEXEC,0600); assert(f>=0); close(f);
 assert(mkdirat(tfd,"nested",0700)==0);
 int nfd=openat(tfd,"nested",O_RDONLY|O_DIRECTORY|O_CLOEXEC); assert(nfd>=0);
 f=openat(nfd,"part.bin",O_CREAT|O_WRONLY|O_EXCL|O_CLOEXEC,0600); assert(f>=0); close(f); close(nfd);
 auto clean=InspectTreeAt(pfd,"tree"); assert(clean.safe && clean.entries_seen==3);
 std::puts("PASS: regular files and nested directories accepted");
 Syscalls open_failure;
 open_failure.open_at = InjectOpenAt;
 open_failure.fd_close = InjectDescriptorClose;
 g_fail_root_open = true;
 g_descriptor_close_calls = 0;
 auto denied_open = InspectTreeAt(pfd, "tree", Limits{}, open_failure);
 assert(!denied_open.safe && denied_open.error_number == EACCES);
 assert(g_descriptor_close_calls == 0);
 g_fail_root_open = false;
 std::puts("PASS: injected root openat failure fails closed");
 Syscalls stat_failure;
 stat_failure.stat_at = InjectStatAt;
 g_fail_root_stat = true;
 auto denied_stat = InspectTreeAt(pfd, "tree", Limits{}, stat_failure);
 assert(!denied_stat.safe && denied_stat.error_number == EIO);
 g_fail_root_stat = false;
 std::puts("PASS: injected root fstatat failure fails closed");
 Syscalls nested_open_failure;
 nested_open_failure.open_at = InjectOpenAt;
 nested_open_failure.fd_close = InjectDescriptorClose;
 g_fail_nested_open = true;
 g_descriptor_close_calls = 0;
 auto denied_nested = InspectTreeAt(pfd, "tree", Limits{}, nested_open_failure);
 assert(!denied_nested.safe && denied_nested.error_number == EACCES);
 assert(g_descriptor_close_calls == 1);
 g_fail_nested_open = false;
 std::puts("PASS: injected nested directory openat failure fails closed");
 Syscalls nested_stat_failure;
 nested_stat_failure.stat_at = InjectStatAt;
 nested_stat_failure.fd_close = InjectDescriptorClose;
 g_fail_nested_stat = true;
 g_nested_stat_calls = 0;
 g_descriptor_close_calls = 0;
 auto denied_nested_stat = InspectTreeAt(pfd, "tree", Limits{}, nested_stat_failure);
 assert(!denied_nested_stat.safe && denied_nested_stat.error_number == EIO);
 assert(g_descriptor_close_calls == 2);
 g_fail_nested_stat = false;
 std::puts("PASS: injected nested fstatat failure fails closed");
 Syscalls descriptor_stat_failure;
 descriptor_stat_failure.stat_fd = InjectStatFd;
 descriptor_stat_failure.fd_close = InjectDescriptorClose;
 g_fail_nested_fd_stat = true;
 g_fd_stat_calls = 0;
 g_descriptor_close_calls = 0;
 auto denied_descriptor_stat = InspectTreeAt(pfd, "tree", Limits{}, descriptor_stat_failure);
 assert(!denied_descriptor_stat.safe && denied_descriptor_stat.error_number == EIO);
 assert(g_descriptor_close_calls == 2);
 g_fail_nested_fd_stat = false;
 std::puts("PASS: injected nested fstat failure fails closed");
 // A descriptor-close failure must not overwrite the earlier fstat error.
 g_fail_nested_fd_stat = true;
 g_fd_stat_calls = 0;
 g_fail_descriptor_close = true;
 g_descriptor_close_error = EBUSY;
 g_descriptor_close_calls = 0;
 auto nested_stat_and_close_error = InspectTreeAt(
     pfd, "tree", Limits{}, descriptor_stat_failure);
 assert(!nested_stat_and_close_error.safe &&
        nested_stat_and_close_error.error_number == EIO);
 assert(g_descriptor_close_calls == 2);
 g_fail_nested_fd_stat = false;
 g_fail_descriptor_close = false;
 g_descriptor_close_error = EIO;
 std::puts("PASS: nested fstat error remains primary when descriptor close fails");
 Syscalls read_failure;
 read_failure.dir_read = InjectDirRead;
 read_failure.dir_close = InjectDirectoryClose;
 g_fail_directory_read = true;
 g_directory_close_calls = 0;
 auto denied_read = InspectTreeAt(pfd, "tree", Limits{}, read_failure);
 assert(!denied_read.safe && denied_read.error_number == EIO);
 assert(g_directory_close_calls == 1);
 g_fail_directory_read = false;
 std::puts("PASS: injected directory stream read failure fails closed and closes stream");
 // A root descriptor-close failure must not replace an earlier tree-read error.
 Syscalls read_and_root_close_failure;
 read_and_root_close_failure.dir_read = InjectDirRead;
 read_and_root_close_failure.fd_close = InjectDescriptorClose;
 g_fail_directory_read = true;
 g_fail_descriptor_close = true;
 g_descriptor_close_error = EBUSY;
 g_descriptor_close_calls = 0;
 auto read_root_close_error = InspectTreeAt(
     pfd, "tree", Limits{}, read_and_root_close_failure);
 assert(!read_root_close_error.safe && read_root_close_error.error_number == EIO);
 assert(g_descriptor_close_calls == 1);
 g_fail_directory_read = false;
 g_fail_descriptor_close = false;
 g_descriptor_close_error = EIO;
 std::puts("PASS: tree-read error remains primary when root descriptor close fails");
 // A closedir error during a readdir-error unwind must not replace the
 // primary read error, and the stream must still receive one close attempt.
 Syscalls read_and_close_failure;
 read_and_close_failure.dir_read = InjectDirRead;
 read_and_close_failure.dir_close = InjectDirectoryClose;
 g_fail_directory_read = true;
 g_fail_directory_close = true;
 g_directory_close_error = EBUSY;
 g_directory_close_calls = 0;
 auto read_close_error = InspectTreeAt(
     pfd, "tree", Limits{}, read_and_close_failure);
 assert(!read_close_error.safe && read_close_error.error_number == EIO);
 assert(g_directory_close_calls == 1);
 g_fail_directory_read = false;
 g_fail_directory_close = false;
 g_directory_close_error = EIO;
 std::puts("PASS: readdir error remains primary when closedir also fails");
 Syscalls second_snapshot_stat_failure;
 second_snapshot_stat_failure.stat_at = InjectStatAt;
 second_snapshot_stat_failure.dir_close = InjectDirectoryClose;
 second_snapshot_stat_failure.fd_close = InjectDescriptorClose;
 g_fail_second_receipt_stat = true;
 g_receipt_stat_calls = 0;
 g_directory_close_calls = 0;
 g_descriptor_close_calls = 0;
 auto second_snapshot_stat_error = InspectTreeAt(
     pfd, "tree", Limits{}, second_snapshot_stat_failure);
 assert(!second_snapshot_stat_error.safe && second_snapshot_stat_error.error_number == EIO);
  // Root and nested directories each take before/after snapshots.
  // The failing root after-snapshot is the fourth stream close overall.
  assert(g_directory_close_calls == 4);
 g_fail_second_receipt_stat = false;
 std::puts("PASS: second-snapshot stat failure closes stream and root descriptor");
 Syscalls second_snapshot_stat_and_close_failure;
 second_snapshot_stat_and_close_failure.stat_at = InjectStatAt;
 second_snapshot_stat_and_close_failure.dir_close = InjectDirectoryClose;
 second_snapshot_stat_and_close_failure.fd_close = InjectDescriptorClose;
 g_fail_second_receipt_stat = true;
 g_receipt_stat_calls = 0;
 g_fail_directory_close_on_call = 4;
 g_directory_close_error = ENOSPC;
 g_directory_close_calls = 0;
 g_descriptor_close_calls = 0;
 auto second_snapshot_double_error = InspectTreeAt(
     pfd, "tree", Limits{}, second_snapshot_stat_and_close_failure);
 assert(!second_snapshot_double_error.safe &&
        second_snapshot_double_error.error_number == EIO);
  // Root and nested before/after streams all close; only the fourth
  // (failing root after-snapshot) close is injected to fail. The earlier
  // second-snapshot stat error must remain the primary failure.
  assert(g_directory_close_calls == 4);
 g_fail_second_receipt_stat = false;
 g_fail_directory_close_on_call = 0;
 g_directory_close_error = EIO;
 std::puts("PASS: second-snapshot stat error remains primary when cleanup fails");
 Syscalls final_root_stat_failure;
 final_root_stat_failure.stat_at = InjectStatAt;
 final_root_stat_failure.fd_close = InjectDescriptorClose;
 g_fail_final_root_stat = true;
 g_root_stat_calls = 0;
 g_descriptor_close_calls = 0;
 auto final_root_stat_error = InspectTreeAt(
     pfd, "tree", Limits{}, final_root_stat_failure);
 assert(!final_root_stat_error.safe && final_root_stat_error.error_number == EIO);
 // Receipt file, nested file, nested directory and root directory descriptors close.
 assert(g_descriptor_close_calls == 4);
 g_fail_final_root_stat = false;
 std::puts("PASS: final root identity revalidation failure closes root descriptor");
 Syscalls stream_open_failure;
 stream_open_failure.dir_open = InjectDirectoryOpenFailure;
 stream_open_failure.fd_close = InjectDescriptorClose;
 g_fail_directory_open = true;
 g_descriptor_close_calls = 0;
 auto denied_stream_open = InspectTreeAt(pfd, "tree", Limits{}, stream_open_failure);
 assert(!denied_stream_open.safe && denied_stream_open.error_number == EMFILE);
 assert(g_descriptor_close_calls == 2);
 g_fail_directory_open = false;
 std::puts("PASS: fdopendir failure fails closed and closes stream/root descriptors");
 // A cleanup error must not overwrite the original fdopendir failure reason.
 g_fail_directory_open = true;
 g_fail_descriptor_close = true;
 g_descriptor_close_calls = 0;
 auto denied_stream_open_and_close = InspectTreeAt(pfd, "tree", Limits{}, stream_open_failure);
 assert(!denied_stream_open_and_close.safe &&
        denied_stream_open_and_close.error_number == EMFILE);
 assert(g_descriptor_close_calls == 2);
 g_fail_directory_open = false;
 g_fail_descriptor_close = false;
 std::puts("PASS: fdopendir error remains primary when descriptor cleanup also fails");
 Syscalls stream_close_failure;
 stream_close_failure.dir_close = InjectDirectoryClose;
 g_fail_directory_close = true;
 auto denied_stream_close = InspectTreeAt(pfd, "tree", Limits{}, stream_close_failure);
 assert(!denied_stream_close.safe && denied_stream_close.error_number == EIO);
 g_fail_directory_close = false;
 std::puts("PASS: injected directory stream close failure fails closed");
 Syscalls close_failure;
 close_failure.fd_close = InjectDescriptorClose;
 g_fail_descriptor_close = true;
 auto denied_close = InspectTreeAt(pfd, "tree", Limits{}, close_failure);
 assert(!denied_close.safe && denied_close.error_number == EIO);
 g_fail_descriptor_close = false;
 std::puts("PASS: injected descriptor close failure fails closed");
 Syscalls fifo_race;
 fifo_race.open_at = InjectOpenAt;
 g_replace_receipt_with_fifo = true;
 auto swapped_fifo = InspectTreeAt(pfd, "tree", Limits{}, fifo_race);
 assert(!swapped_fifo.safe);
 std::puts("PASS: regular-file-to-FIFO substitution fails closed without blocking");
 // Restore a regular receipt for the directory replacement race.
 assert(unlinkat(tfd, "receipt.db", 0) == 0);
 f = openat(tfd, "receipt.db", O_CREAT|O_WRONLY|O_EXCL|O_CLOEXEC, 0600);
 assert(f >= 0); close(f);
 Syscalls nested_race;
 nested_race.stat_at = InjectStatAt;
 g_replace_nested_directory = true;
 g_nested_stat_calls = 0;
 auto replaced_nested = InspectTreeAt(pfd, "tree", Limits{}, nested_race);
 assert(!replaced_nested.safe && replaced_nested.error_number == ESTALE);
 g_replace_nested_directory = false;
 std::puts("PASS: nested directory replacement detected at final revalidation");
 Syscalls disappearance_race;
 disappearance_race.open_at = InjectOpenAt;
 g_remove_nested_before_open = true;
 auto disappeared = InspectTreeAt(pfd, "tree", Limits{}, disappearance_race);
 assert(!disappeared.safe && disappeared.error_number == ENOENT);
 std::puts("PASS: directory disappearance between snapshot and open rejected");
 // Remove the displaced populated directory before reusing its test name.
 assert(unlinkat(tfd, "nested.gone", AT_REMOVEDIR) == 0);
 assert(unlinkat(tfd, "nested.old/part.bin", 0) == 0);
 assert(unlinkat(tfd, "nested.old", AT_REMOVEDIR) == 0);
 assert(mkdirat(tfd, "nested", 0700) == 0);
 Syscalls symlink_race;
 symlink_race.open_at = InjectOpenAt;
 g_symlink_nested_before_open = true;
 auto substituted_link = InspectTreeAt(pfd, "tree", Limits{}, symlink_race);
 assert(!substituted_link.safe);
 std::puts("PASS: directory-to-symlink substitution rejected");
 // Recreate a valid tree for before/after snapshot mutation checks.
 assert(unlinkat(tfd, "nested", 0) == 0);
 assert(unlinkat(tfd, "nested.gone", AT_REMOVEDIR) == 0);
 assert(mkdirat(tfd, "nested", 0700) == 0);
 f = openat(tfd, "receipt.db", O_CREAT|O_WRONLY|O_EXCL|O_CLOEXEC, 0600);
 if (f < 0 && errno == EEXIST) f = openat(tfd, "receipt.db", O_WRONLY|O_CLOEXEC);
 assert(f >= 0); close(f);
 struct stat root_stat {};
 assert(::fstat(tfd, &root_stat) == 0);
 g_root_device = root_stat.st_dev;
 g_root_inode = root_stat.st_ino;
 Syscalls add_race;
 add_race.dir_open = InjectDirectoryOpen;
 g_mutate_root_snapshot = true; g_root_stream_count = 0;
 g_add_entry_between_snapshots = true;
 auto added = InspectTreeAt(pfd, "tree", Limits{}, add_race);
 assert(!added.safe && added.error_number == ESTALE);
 std::puts("PASS: insertion between directory snapshots detected");
 assert(unlinkat(tfd, "late.entry", 0) == 0);
 Syscalls remove_race;
 remove_race.dir_open = InjectDirectoryOpen;
 g_mutate_root_snapshot = true; g_root_stream_count = 0;
 g_remove_entry_between_snapshots = true;
 auto removed = InspectTreeAt(pfd, "tree", Limits{}, remove_race);
 assert(!removed.safe && removed.error_number == ESTALE);
 std::puts("PASS: removal between directory snapshots detected");
 assert(symlinkat("/etc/passwd",tfd,"escape-link")==0);
 auto link=InspectTreeAt(pfd,"tree"); assert(!link.safe && link.error_number==ELOOP);
 std::puts("PASS: symlink rejected without following target");
 assert(unlinkat(tfd,"escape-link",0)==0);
 assert(mkfifoat(tfd,"special.pipe",0600)==0);
 auto special=InspectTreeAt(pfd,"tree"); assert(!special.safe);
 std::puts("PASS: special filesystem entry rejected");
 assert(unlinkat(tfd,"special.pipe",0)==0);
 Limits tiny; tiny.max_entries=1;
 auto bounded=InspectTreeAt(pfd,"tree",tiny); assert(!bounded.safe && bounded.error_number==E2BIG);
 std::puts("PASS: entry-count limit fails closed");
 // The entry-budget error must remain primary if closing the directory stream
 // also reports a failure on this early-return path.
 Limits tiny_with_close_failure; tiny_with_close_failure.max_entries=1;
 Syscalls budget_cleanup_failure;
 budget_cleanup_failure.dir_close = InjectDirectoryClose;
 g_fail_directory_close = true;
 g_directory_close_error = EBUSY;
 g_directory_close_calls = 0;
 auto bounded_close_failure = InspectTreeAt(
     pfd, "tree", tiny_with_close_failure, budget_cleanup_failure);
 assert(!bounded_close_failure.safe && bounded_close_failure.error_number == E2BIG);
 assert(g_directory_close_calls == 1);
 g_fail_directory_close = false;
 g_directory_close_error = EIO;
 std::puts("PASS: entry-budget error preserved when stream cleanup fails");
 auto missing=InspectTreeAt(pfd,"not-present"); assert(missing.safe);
 std::puts("PASS: missing generation is represented safely");
 Limits shallow; shallow.max_depth=1;
 auto too_deep=InspectTreeAt(pfd,"tree",shallow); assert(!too_deep.safe && too_deep.error_number==ELOOP);
 std::puts("PASS: recursion-depth limit fails closed");
 assert(symlinkat("tree",pfd,"tree-link")==0);
 auto root_link=InspectTreeAt(pfd,"tree-link"); assert(!root_link.safe && root_link.error_number==ELOOP);
 std::puts("PASS: symlink generation root rejected");
 assert(unlinkat(pfd,"tree-link",0)==0);
 close(tfd); close(pfd);
 std::string cmd="rm -rf '"+root+"'";
 assert(std::system(cmd.c_str())==0);
 return 0;
}
