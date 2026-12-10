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
