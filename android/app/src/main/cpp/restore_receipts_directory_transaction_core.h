#ifndef MONEY_MANAGER_RECEIPTS_DIRECTORY_TRANSACTION_CORE_H_
#define MONEY_MANAGER_RECEIPTS_DIRECTORY_TRANSACTION_CORE_H_
#include <cerrno>
#include <cstdint>
#include <string>
namespace money_manager_receipts_transaction {
enum class EntryKind { kMissing, kDirectory, kOther, kUnknown };
enum class JournalPhase { kInstallSelectedReceiptsIntent, kInstallSelectedReceiptsComplete, kManualReview };
enum class ResultPhase { kNotStarted, kInstallSelectedReceiptsIntent, kInstallSelectedReceiptsComplete };
enum class Status { kInstalled, kRejectedBeforeMutation, kStoppedForManualReview, kLockUnavailable };
enum class LockDisposition { kCallerMayRelease, kCallerMustRetain };
struct Identity { uint64_t device=0, inode=0; bool valid=false; };
struct Entry { EntryKind kind=EntryKind::kUnknown; Identity identity; };
struct Inspection {
 Entry canonical, original, selected;
 Identity canonical_parent, staging_parent;
 bool parent_identities_valid=false, same_filesystem=false;
 bool descriptor_relative_no_follow=false, all_descriptors_revalidated=false;
 bool all_tree_entries_safe=false;
};
struct JournalTransition {
 JournalPhase phase=JournalPhase::kInstallSelectedReceiptsIntent;
 std::string expected_previous_snapshot, next_snapshot;
};
struct Binding {
 std::string profile_id, transaction_id, original_name, selected_name;
 JournalTransition intent, complete, manual_before_intent, manual_after_intent;
};
struct Result {
 Status status=Status::kRejectedBeforeMutation; int error_number=EINVAL;
 ResultPhase last_phase=ResultPhase::kNotStarted; bool mutation_started=false;
 LockDisposition lock_disposition=LockDisposition::kCallerMustRetain;
};
inline bool SameIdentity(const Identity&a,const Identity&b){return a.valid&&b.valid&&a.device==b.device&&a.inode==b.inode;}
inline bool ValidDirectory(const Entry&e){return e.kind==EntryKind::kDirectory&&e.identity.valid;}
inline bool ValidMissing(const Entry&e){return e.kind==EntryKind::kMissing&&!e.identity.valid;}
inline bool ValidProfileUuid(const std::string& value){
 if(value.size()!=36||value[8]!='-'||value[13]!='-'||value[18]!='-'||value[23]!='-'||value[14]!='4')return false;
 if(value[19]!='8'&&value[19]!='9'&&value[19]!='a'&&value[19]!='b')return false;
 for(size_t i=0;i<value.size();++i){
  if(i==8||i==13||i==18||i==23)continue;
  const char c=value[i];
  if(!((c>='0'&&c<='9')||(c>='a'&&c<='f')))return false;
 }
 return true;
}
inline bool ValidTransition(const JournalTransition&t,JournalPhase expected){
 return t.phase==expected&&!t.expected_previous_snapshot.empty()&&!t.next_snapshot.empty()&&
 t.expected_previous_snapshot.size()<=16*1024&&t.next_snapshot.size()<=16*1024&&
 t.expected_previous_snapshot!=t.next_snapshot;
}
inline bool ValidBinding(const Binding&b){
 const auto safe=[](const std::string&s){if(s.empty()||s.size()>120||s=="."||s=="..")return false;for(unsigned char c:s)if(!((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='_'||c=='-'))return false;return true;};
 const bool valid_transitions=
  ValidTransition(b.intent,JournalPhase::kInstallSelectedReceiptsIntent)&&
  ValidTransition(b.complete,JournalPhase::kInstallSelectedReceiptsComplete)&&
  ValidTransition(b.manual_before_intent,JournalPhase::kManualReview)&&
  ValidTransition(b.manual_after_intent,JournalPhase::kManualReview);
 const bool valid_journal_edges=
  b.manual_before_intent.expected_previous_snapshot==b.intent.expected_previous_snapshot&&
  b.complete.expected_previous_snapshot==b.intent.next_snapshot&&
  b.manual_after_intent.expected_previous_snapshot==b.intent.next_snapshot&&
  b.manual_before_intent.next_snapshot!=b.intent.next_snapshot&&
  b.manual_after_intent.next_snapshot!=b.complete.next_snapshot&&
  b.manual_before_intent.next_snapshot!=b.complete.next_snapshot&&
  b.manual_before_intent.next_snapshot!=b.manual_after_intent.next_snapshot&&
  b.manual_after_intent.next_snapshot!=b.intent.expected_previous_snapshot;
 return valid_transitions&&valid_journal_edges&&ValidProfileUuid(b.profile_id)&&
  safe(b.transaction_id)&&safe(b.original_name)&&safe(b.selected_name)&&
  b.original_name!=b.profile_id&&b.selected_name!=b.profile_id&&
  b.original_name!=b.selected_name&&b.transaction_id!=b.profile_id&&
  b.transaction_id!=b.original_name&&b.transaction_id!=b.selected_name;
}
class Operations {
 public: virtual ~Operations()=default;
 virtual bool VerifyCallerHeldProfileLock(const Binding&,int*)=0;
 virtual bool Inspect(const Binding&,Inspection*,int*)=0;
 virtual bool AppendDurableJournal(const Binding&,const JournalTransition&,int*)=0;
 virtual bool RenameCanonicalToOriginal(const Binding&,int*)=0;
 virtual bool RenameSelectedToCanonical(const Binding&,int*)=0;
 virtual bool SyncAffectedParents(const Binding&,bool both_parents,int*)=0;
 
};
inline bool ValidPreflight(const Inspection&v){
 return ValidDirectory(v.canonical)&&ValidMissing(v.original)&&ValidDirectory(v.selected)&&v.parent_identities_valid&&v.canonical_parent.valid&&v.staging_parent.valid&&v.same_filesystem&&v.canonical_parent.device==v.staging_parent.device&&v.descriptor_relative_no_follow&&v.all_descriptors_revalidated&&v.all_tree_entries_safe&&!SameIdentity(v.canonical.identity,v.selected.identity);
}
inline bool ValidAfterPreserve(const Inspection&v,const Identity&old_id,const Identity&selected_id,const Identity&canonical_parent,const Identity&staging_parent){
 return ValidMissing(v.canonical)&&ValidDirectory(v.original)&&SameIdentity(v.original.identity,old_id)&&ValidDirectory(v.selected)&&SameIdentity(v.selected.identity,selected_id)&&v.parent_identities_valid&&SameIdentity(v.canonical_parent,canonical_parent)&&SameIdentity(v.staging_parent,staging_parent)&&v.same_filesystem&&v.canonical_parent.device==v.staging_parent.device&&v.descriptor_relative_no_follow&&v.all_descriptors_revalidated&&v.all_tree_entries_safe;
}
inline bool ValidAfterPromote(const Inspection&v,const Identity&old_id,const Identity&selected_id,const Identity&canonical_parent,const Identity&staging_parent){
 return ValidDirectory(v.canonical)&&SameIdentity(v.canonical.identity,selected_id)&&ValidDirectory(v.original)&&SameIdentity(v.original.identity,old_id)&&ValidMissing(v.selected)&&v.parent_identities_valid&&SameIdentity(v.canonical_parent,canonical_parent)&&SameIdentity(v.staging_parent,staging_parent)&&v.same_filesystem&&v.canonical_parent.device==v.staging_parent.device&&v.descriptor_relative_no_follow&&v.all_descriptors_revalidated&&v.all_tree_entries_safe;
}
inline Result Run(Operations&ops,const Binding&binding){
 Result result{};int error=0;
 if(!ValidBinding(binding)){result.error_number=EINVAL;return result;}
 if(!ops.VerifyCallerHeldProfileLock(binding,&error)){result.status=Status::kLockUnavailable;result.error_number=error?error:EBUSY;return result;}
 const auto stop=[&](int failure,ResultPhase last,bool mutated,bool journal_append_safe=true){
  Result out{};out.status=Status::kStoppedForManualReview;out.error_number=failure?failure:EIO;out.last_phase=last;out.mutation_started=mutated;
  int je=0;
  if(!journal_append_safe){out.lock_disposition=LockDisposition::kCallerMustRetain;return out;}
  const JournalTransition& manual=last==ResultPhase::kNotStarted?binding.manual_before_intent:binding.manual_after_intent;
  if(ops.AppendDurableJournal(binding,manual,&je)){out.lock_disposition=LockDisposition::kCallerMayRelease;}
  else{out.lock_disposition=LockDisposition::kCallerMustRetain;if(je)out.error_number=je;}
  return out;
 };
 Inspection before{};
 if(!ops.Inspect(binding,&before,&error)||!ValidPreflight(before))return stop(error?error:EINVAL,ResultPhase::kNotStarted,false);
 const Identity old_id=before.canonical.identity, selected_id=before.selected.identity;
 const Identity canonical_parent=before.canonical_parent, staging_parent=before.staging_parent;
 if(!ops.AppendDurableJournal(binding,binding.intent,&error))return stop(error,ResultPhase::kInstallSelectedReceiptsIntent,false,false);
 result.last_phase=ResultPhase::kInstallSelectedReceiptsIntent;
 if(!ops.RenameCanonicalToOriginal(binding,&error))return stop(error,result.last_phase,true);
 result.mutation_started=true;
 if(!ops.SyncAffectedParents(binding,false,&error))return stop(error,result.last_phase,true);
 Inspection preserved{};
 if(!ops.Inspect(binding,&preserved,&error)||!ValidAfterPreserve(preserved,old_id,selected_id,canonical_parent,staging_parent))return stop(error?error:ESTALE,result.last_phase,true);
 if(!ops.RenameSelectedToCanonical(binding,&error))return stop(error,result.last_phase,true);
 if(!ops.SyncAffectedParents(binding,true,&error))return stop(error,result.last_phase,true);
 Inspection installed{};
 if(!ops.Inspect(binding,&installed,&error)||!ValidAfterPromote(installed,old_id,selected_id,canonical_parent,staging_parent))return stop(error?error:ESTALE,result.last_phase,true);
 if(!ops.AppendDurableJournal(binding,binding.complete,&error))return stop(error,result.last_phase,true,false);
 result.last_phase=ResultPhase::kInstallSelectedReceiptsComplete;
 result.status=Status::kInstalled;result.error_number=0;result.last_phase=ResultPhase::kInstallSelectedReceiptsComplete;result.mutation_started=true;result.lock_disposition=LockDisposition::kCallerMayRelease;return result;
}
}
#endif
