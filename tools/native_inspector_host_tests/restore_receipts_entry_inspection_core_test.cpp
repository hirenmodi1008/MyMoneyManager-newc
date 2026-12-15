#include <cassert>
#include <cstdio>
#include <sys/stat.h>
#include "../../android/app/src/main/cpp/restore_receipts_entry_inspection_core.h"
using namespace money_manager_receipts_entry_inspection;
int main() {
 struct stat d{}; d.st_mode=S_IFDIR|0700; d.st_dev=8; d.st_ino=101;
 struct stat l{}; l.st_mode=S_IFLNK|0777; l.st_dev=8; l.st_ino=102;
 struct stat f{}; f.st_mode=S_IFREG|0600; f.st_dev=8; f.st_ino=103;
 auto m=ClassifyNamedEntry(false,d), dir=ClassifyNamedEntry(true,d);
 auto link=ClassifyNamedEntry(true,l), file=ClassifyNamedEntry(true,f);
 assert(m.kind==EntryKind::kMissing&&!m.has_identity);
 assert(dir.kind==EntryKind::kDirectory&&dir.has_identity);
 assert(link.kind==EntryKind::kSymlink&&file.kind==EntryKind::kOther);
 std::puts("PASS: missing/directory/symlink/other classification");
 assert(SameObservation(dir,ClassifyNamedEntry(true,d)));
 assert(SameObservation(m,MissingEntry()));
 assert(!SameObservation(dir,m));
 struct stat changed=d; changed.st_ino=999;
 assert(!SameObservation(dir,ClassifyNamedEntry(true,changed)));
 changed=d; changed.st_mode=S_IFDIR|0755;
 assert(!SameObservation(dir,ClassifyNamedEntry(true,changed)));
 std::puts("PASS: stable observation and inode/mode replacement detection");
 struct stat opened=d, after=d;
 assert(OpenedDirectoryMatchesNamedEntry(d,opened,after));
 opened.st_ino=202; assert(!OpenedDirectoryMatchesNamedEntry(d,opened,after));
 opened=d; after.st_dev=9; assert(!OpenedDirectoryMatchesNamedEntry(d,opened,after));
 after=d; after.st_mode=S_IFLNK|0777;
 assert(!OpenedDirectoryMatchesNamedEntry(d,opened,after));
 assert(SameDirectoryIdentity(d,opened));
 assert(!SameDirectoryIdentity(d,l));
 std::puts("PASS: opened descriptor and named edge identity revalidation");
 return 0;
}
