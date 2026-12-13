#ifndef MONEY_MANAGER_RECEIPTS_DIRECTORY_TRANSACTION_CORE_H_
#define MONEY_MANAGER_RECEIPTS_DIRECTORY_TRANSACTION_CORE_H_
#include <cerrno>
#include <cstdint>
#include <string>
namespace money_manager_receipts_transaction {
enum class EntryKind { kMissing, kDirectory, kOther, kUnknown };
enum class Phase { kPrepared, kPreserveOriginalIntent, kPreserveOriginalComplete, kPromoteSelectedIntent, kPromoteSelectedComplete, kManualReview };
enum class Status { kInstalled, kRejectedBeforeMutation, kStoppedForManualReview, kLockUnavailable };
struct Identity { uint64_t device=0, inode=0; bool valid=false; };
struct Entry { EntryKind kind=EntryKind::kUnknown; Identity identity; };
struct Inspection {
 Entry canonical, original, selected;
 Identity canonical_parent, staging_parent;
 bool parent_identities_valid=false, same_filesystem=false;
 bool descriptor_relative_no_follow=false, all_descriptors_revalidated=false;
 bool all_tree_entries_safe=false;
};
struct Binding { std::string profile_id, transaction_id, original_name, selected_name; };
struct Result {
 Status status=Status::kRejectedBeforeMutation; int error_number=EINVAL;
 Phase last_phase=Phase::kPrepared; bool mutation_started=false;
 bool lock_released=false, lock_retained_for_recovery=false;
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
inline bool ValidBinding(const Binding&b){
 const auto safe=[](const std::string&s){if(s.empty()||s.size()>120||s=="."||s=="..")return false;for(unsigned char c:s)if(!((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='_'||c=='-'))return false;return true;};
 return ValidProfileUuid(b.profile_id)&&safe(b.transaction_id)&&safe(b.original_name)&&safe(b.selected_name)&&b.original_name!=b.profile_id&&b.selected_name!=b.profile_id&&b.original_name!=b.selected_name&&b.transaction_id!=b.profile_id&&b.transaction_id!=b.original_name&&b.transaction_id!=b.selected_name;
}
class Operations {
 public: virtual ~Operations()=default;
 virtual bool AcquireProfileLock(const Binding&,int*)=0;
 virtual bool Inspect(const Binding&,Inspection*,int*)=0;
 virtual bool AppendDurableJournal(const Binding&,Phase,int*)=0;
 virtual bool RenameCanonicalToOriginal(const Binding&,int*)=0;
 virtual bool RenameSelectedToCanonical(const Binding&,int*)=0;
 virtual bool SyncAffectedParents(const Binding&,bool both_parents,int*)=0;
 virtual bool ReleaseProfileLock(const Binding&,int*)=0;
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
 if(!ops.AcquireProfileLock(binding,&error)){result.status=Status::kLockUnavailable;result.error_number=error?error:EBUSY;return result;}
 const auto stop=[&](int failure,Phase last,bool mutated,bool journal_append_safe=true){
  Result out{};out.status=Status::kStoppedForManualReview;out.error_number=failure?failure:EIO;out.last_phase=last;out.mutation_started=mutated;
  int je=0;
  if(!journal_append_safe){out.lock_retained_for_recovery=true;return out;}
  if(ops.AppendDurableJournal(binding,Phase::kManualReview,&je)){int re=0;out.lock_released=ops.ReleaseProfileLock(binding,&re);out.lock_retained_for_recovery=!out.lock_released;if(!out.lock_released&&re)out.error_number=re;}
  else{out.lock_retained_for_recovery=true;if(je)out.error_number=je;}
  return out;
 };
 Inspection before{};
 if(!ops.Inspect(binding,&before,&error)||!ValidPreflight(before))return stop(error?error:EINVAL,Phase::kPrepared,false);
 const Identity old_id=before.canonical.identity, selected_id=before.selected.identity;
 const Identity canonical_parent=before.canonical_parent, staging_parent=before.staging_parent;
 if(!ops.AppendDurableJournal(binding,Phase::kPrepared,&error))return stop(error,Phase::kPrepared,false,false);
 result.last_phase=Phase::kPrepared;
 if(!ops.AppendDurableJournal(binding,Phase::kPreserveOriginalIntent,&error))return stop(error,Phase::kPrepared,false,false);
 result.last_phase=Phase::kPreserveOriginalIntent;
 if(!ops.RenameCanonicalToOriginal(binding,&error))return stop(error,result.last_phase,true);
 result.mutation_started=true;
 if(!ops.SyncAffectedParents(binding,false,&error))return stop(error,result.last_phase,true);
 Inspection preserved{};
 if(!ops.Inspect(binding,&preserved,&error)||!ValidAfterPreserve(preserved,old_id,selected_id,canonical_parent,staging_parent))return stop(error?error:ESTALE,result.last_phase,true);
 if(!ops.AppendDurableJournal(binding,Phase::kPreserveOriginalComplete,&error))return stop(error,result.last_phase,true,false);
 result.last_phase=Phase::kPreserveOriginalComplete;
 if(!ops.AppendDurableJournal(binding,Phase::kPromoteSelectedIntent,&error))return stop(error,result.last_phase,true,false);
 result.last_phase=Phase::kPromoteSelectedIntent;
 if(!ops.RenameSelectedToCanonical(binding,&error))return stop(error,result.last_phase,true);
 if(!ops.SyncAffectedParents(binding,true,&error))return stop(error,result.last_phase,true);
 Inspection installed{};
 if(!ops.Inspect(binding,&installed,&error)||!ValidAfterPromote(installed,old_id,selected_id,canonical_parent,staging_parent))return stop(error?error:ESTALE,result.last_phase,true);
 if(!ops.AppendDurableJournal(binding,Phase::kPromoteSelectedComplete,&error))return stop(error,result.last_phase,true,false);
 result.last_phase=Phase::kPromoteSelectedComplete;
 int re=0;
 if(!ops.ReleaseProfileLock(binding,&re)){result.status=Status::kStoppedForManualReview;result.error_number=re?re:EIO;result.last_phase=Phase::kPromoteSelectedComplete;result.mutation_started=true;result.lock_retained_for_recovery=true;return result;}
 result.status=Status::kInstalled;result.error_number=0;result.last_phase=Phase::kPromoteSelectedComplete;result.mutation_started=true;result.lock_released=true;return result;
}
}
#endif
