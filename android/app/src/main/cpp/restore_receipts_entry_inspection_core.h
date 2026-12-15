#ifndef MONEY_MANAGER_RESTORE_RECEIPTS_ENTRY_INSPECTION_CORE_H_
#define MONEY_MANAGER_RESTORE_RECEIPTS_ENTRY_INSPECTION_CORE_H_
#include <sys/stat.h>
namespace money_manager_receipts_entry_inspection {
enum class EntryKind { kMissing=0, kDirectory=1, kOther=2, kSymlink=3, kUnknown=4 };
struct EntryObservation { EntryKind kind; dev_t device; ino_t inode; mode_t mode; bool has_identity; };
inline EntryObservation MissingEntry() { return {EntryKind::kMissing,0,0,0,false}; }
inline EntryObservation ClassifyNamedEntry(bool exists,const struct stat& value) {
 if(!exists) return MissingEntry();
 if(S_ISLNK(value.st_mode)) return {EntryKind::kSymlink,value.st_dev,value.st_ino,value.st_mode,true};
 if(S_ISDIR(value.st_mode)) return {EntryKind::kDirectory,value.st_dev,value.st_ino,value.st_mode,true};
 return {EntryKind::kOther,value.st_dev,value.st_ino,value.st_mode,true};
}
inline EntryObservation DecodeObservation(long long kind,long long device,long long inode,long long mode) {
 const auto entry_kind=static_cast<EntryKind>(kind);
 const bool has_identity=entry_kind!=EntryKind::kMissing && entry_kind!=EntryKind::kUnknown;
 return {entry_kind,static_cast<dev_t>(device),static_cast<ino_t>(inode),static_cast<mode_t>(mode),has_identity};
}
inline bool SameObservation(const EntryObservation& a,const EntryObservation& b) {
 if(a.kind!=b.kind || a.has_identity!=b.has_identity) return false;
 return !a.has_identity || (a.device==b.device && a.inode==b.inode && a.mode==b.mode);
}
inline bool OpenedDirectoryMatchesNamedEntry(const struct stat& before,const struct stat& opened,const struct stat& after) {
 return S_ISDIR(before.st_mode)&&S_ISDIR(opened.st_mode)&&S_ISDIR(after.st_mode)&&
 before.st_dev==opened.st_dev&&before.st_ino==opened.st_ino&&
 opened.st_dev==after.st_dev&&opened.st_ino==after.st_ino;
}
inline bool SameDirectoryIdentity(const struct stat& a,const struct stat& b) {
 return S_ISDIR(a.st_mode)&&S_ISDIR(b.st_mode)&&a.st_dev==b.st_dev&&a.st_ino==b.st_ino;
}
}
#endif
