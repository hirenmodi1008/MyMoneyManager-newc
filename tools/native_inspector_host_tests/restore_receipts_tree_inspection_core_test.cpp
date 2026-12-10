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
static bool g_replace_nested_directory = false;
static int g_nested_stat_calls = 0;
static bool g_fail_nested_stat = false;
static int g_fd_stat_calls = 0;
static bool g_fail_nested_fd_stat = false;
static bool g_replace_receipt_with_fifo = false;
static bool g_fail_directory_close = false;
static int InjectOpenAt(int fd, const char* path, int flags) {
 if (g_fail_root_open && std::string(path) == "tree") { errno = EACCES; return -1; }
 if (g_fail_nested_open && std::string(path) == "nested") { errno = EACCES; return -1; }
 if (g_replace_receipt_with_fifo && std::string(path) == "receipt.db") {
   assert(unlinkat(fd, path, 0) == 0);
   assert(mkfifoat(fd, path, 0600) == 0);
   g_replace_receipt_with_fifo = false;
 }
 return DefaultOpenAt(fd, path, flags);
}
static int InjectStatAt(int fd, const char* path, struct stat* value, int flags) {
 if (g_fail_root_stat && std::string(path) == "tree") { errno = EIO; return -1; }
 if (g_fail_nested_stat && std::string(path) == "nested" &&
     ++g_nested_stat_calls == 2) { errno = EIO; return -1; }
 if (g_replace_nested_directory && std::string(path) == "nested" &&
     ++g_nested_stat_calls == 3) {
   assert(renameat(fd, "nested", fd, "nested.old") == 0);
   assert(mkdirat(fd, "nested", 0700) == 0);
 }
 return ::fstatat(fd, path, value, flags);
}

static dirent* InjectDirRead(DIR* stream) {
 if (g_fail_directory_read) { errno = EIO; return nullptr; }
 return ::readdir(stream);
}
static int InjectDirectoryClose(DIR* stream) {
 const int result = ::closedir(stream);
 if (g_fail_directory_close) { errno = EIO; return -1; }
 return result;
}
static int InjectDescriptorClose(int fd) {
 const int result = ::close(fd);
 if (g_fail_descriptor_close) { errno = EIO; return -1; }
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
 g_fail_root_open = true;
 auto denied_open = InspectTreeAt(pfd, "tree", Limits{}, open_failure);
 assert(!denied_open.safe && denied_open.error_number == EACCES);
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
 g_fail_nested_open = true;
 auto denied_nested = InspectTreeAt(pfd, "tree", Limits{}, nested_open_failure);
 assert(!denied_nested.safe && denied_nested.error_number == EACCES);
 g_fail_nested_open = false;
 std::puts("PASS: injected nested directory openat failure fails closed");
 Syscalls nested_stat_failure;
 nested_stat_failure.stat_at = InjectStatAt;
 g_fail_nested_stat = true;
 g_nested_stat_calls = 0;
 auto denied_nested_stat = InspectTreeAt(pfd, "tree", Limits{}, nested_stat_failure);
 assert(!denied_nested_stat.safe && denied_nested_stat.error_number == EIO);
 g_fail_nested_stat = false;
 std::puts("PASS: injected nested fstatat failure fails closed");
 Syscalls descriptor_stat_failure;
 descriptor_stat_failure.stat_fd = InjectStatFd;
 g_fail_nested_fd_stat = true;
 g_fd_stat_calls = 0;
 auto denied_descriptor_stat = InspectTreeAt(pfd, "tree", Limits{}, descriptor_stat_failure);
 assert(!denied_descriptor_stat.safe && denied_descriptor_stat.error_number == EIO);
 g_fail_nested_fd_stat = false;
 std::puts("PASS: injected nested fstat failure fails closed");
 Syscalls read_failure;
 read_failure.dir_read = InjectDirRead;
 g_fail_directory_read = true;
 auto denied_read = InspectTreeAt(pfd, "tree", Limits{}, read_failure);
 assert(!denied_read.safe && denied_read.error_number == EIO);
 g_fail_directory_read = false;
 std::puts("PASS: injected directory stream read failure fails closed");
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
