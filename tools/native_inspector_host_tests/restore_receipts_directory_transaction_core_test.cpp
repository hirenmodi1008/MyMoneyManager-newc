#include <cassert>
#include <cerrno>
#include <cstdio>
#include <string>
#include <vector>

#include "../../android/app/src/main/cpp/restore_receipts_directory_transaction_core.h"

using namespace money_manager_receipts_transaction;

class FakeOperations final : public Operations {
 public:
  Binding binding{
    "123e4567-e89b-42d3-a456-426614174000","txn_1","original_1","selected_1",
    {JournalPhase::kInstallSelectedReceiptsIntent,"snapshot-5","snapshot-6"},
    {JournalPhase::kInstallSelectedReceiptsComplete,"snapshot-6","snapshot-7"},
    {JournalPhase::kManualReview,"snapshot-5","manual-from-5"},
    {JournalPhase::kManualReview,"snapshot-6","manual-from-6"}
  };
  Inspection state{};
  bool locked=true;
  bool lock_verified=false;
  bool invalid_preflight=false;
  std::string fail_operation;
  bool fail_manual_journal=false;
  bool change_parent_after_first_rename=false;
  bool unsafe_final_tree=false;
  int inspection_count=0;
  int fail_inspection_number=0;
  std::vector<std::string> trace;
  std::vector<JournalPhase> journal;
  std::vector<std::string> journal_previous, journal_next;

  FakeOperations() {
    state.canonical={EntryKind::kDirectory,{1,101,true}};
    state.original={EntryKind::kMissing,{0,0,false}};
    state.selected={EntryKind::kDirectory,{1,202,true}};
    state.canonical_parent={1,11,true};
    state.staging_parent={1,22,true};
    state.parent_identities_valid=true;
    state.same_filesystem=true;
    state.descriptor_relative_no_follow=true;
    state.all_descriptors_revalidated=true;
    state.all_tree_entries_safe=true;
  }

  bool Step(const std::string& name,int* error) {
    trace.push_back(name);
    if(fail_operation==name){*error=EIO;return false;}
    return true;
  }
  bool VerifyCallerHeldProfileLock(const Binding&,int* e) override {
    if(!Step("verify-lock",e)) return false;
    lock_verified=locked;
    if(!lock_verified)*e=EBUSY;
    return lock_verified;
  }
  bool Inspect(const Binding&,Inspection* out,int* e) override {
    if(!Step("inspect",e))return false;
    ++inspection_count;
    if(fail_inspection_number==inspection_count){*e=EIO;return false;}
    *out=state;
    if(invalid_preflight && state.canonical.kind==EntryKind::kDirectory &&
       state.original.kind==EntryKind::kMissing)out->descriptor_relative_no_follow=false;
    if(unsafe_final_tree && inspection_count==3)out->all_tree_entries_safe=false;
    return true;
  }
  bool AppendDurableJournal(const Binding&,const JournalTransition& transition,int* e) override {
    const JournalPhase phase=transition.phase;
    const std::string name=phase==JournalPhase::kManualReview?"journal-manual":"journal-"+std::to_string(static_cast<int>(phase));
    if(fail_manual_journal && phase==JournalPhase::kManualReview){trace.push_back(name);*e=ENOSPC;return false;}
    if(!Step(name,e)) return false;
    journal.push_back(phase);
    journal_previous.push_back(transition.expected_previous_snapshot);
    journal_next.push_back(transition.next_snapshot);
    return true;
  }
  bool RenameCanonicalToOriginal(const Binding&,int* e) override {
    if(!Step("rename-c-o",e))return false;
    state.original=state.canonical;state.canonical={EntryKind::kMissing,{0,0,false}};
    if(change_parent_after_first_rename)state.canonical_parent.inode=999;
    return true;
  }
  bool RenameSelectedToCanonical(const Binding&,int* e) override {
    if(!Step("rename-s-c",e))return false;
    state.canonical=state.selected;state.selected={EntryKind::kMissing,{0,0,false}};return true;
  }
  bool SyncAffectedParents(const Binding&,bool both,int* e) override {
    return Step(both?"sync-both":"sync-canonical",e);
  }
};

int main() {
  {
    FakeOperations ops;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kInstalled && result.lock_disposition==LockDisposition::kCallerMayRelease && ops.locked);
    assert(result.last_phase==ResultPhase::kInstallSelectedReceiptsComplete);
    assert(ValidAfterPromote(ops.state,{1,101,true},{1,202,true},{1,11,true},{1,22,true}));
    assert(ops.journal.size()==2);
    assert(ops.journal[0]==JournalPhase::kInstallSelectedReceiptsIntent);
    assert(ops.journal[1]==JournalPhase::kInstallSelectedReceiptsComplete);
    assert(ops.journal_previous[0]=="snapshot-5" && ops.journal_next[0]=="snapshot-6");
    assert(ops.journal_previous[1]=="snapshot-6" && ops.journal_next[1]=="snapshot-7");
    std::puts("PASS: C->O then S->C uses durable journal and verification ordering");
  }
  {
    FakeOperations ops;ops.fail_operation="rename-c-o";
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease && ops.locked);
    assert(ValidDirectory(ops.state.canonical));
    assert(ValidMissing(ops.state.original));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    assert(ops.journal_previous.back()=="snapshot-6" && ops.journal_next.back()=="manual-from-6");
    std::puts("PASS: failed first rename records manual review without mutation");
  }
  {
    FakeOperations ops;ops.fail_operation="sync-canonical";
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease);
    assert(ValidMissing(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ValidDirectory(ops.state.selected));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    std::puts("PASS: interrupted preserve leaves evidence and does not auto-rollback");
  }
  {
    FakeOperations ops;ops.change_parent_after_first_rename=true;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease);
    assert(ValidMissing(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    std::puts("PASS: parent directory identity substitution blocks second rename");
  }
  {
    FakeOperations ops;ops.fail_operation="sync-both";
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease);
    assert(ValidDirectory(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ValidMissing(ops.state.selected));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    std::puts("PASS: interrupted promotion leaves both generations and no auto-rollback");
  }
  {
    FakeOperations ops;ops.unsafe_final_tree=true;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease && ops.locked);
    assert(ValidDirectory(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ValidMissing(ops.state.selected));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    std::puts("PASS: final promoted receipt tree must pass recursive safety inspection");
  }
  {
    FakeOperations ops;ops.invalid_preflight=true;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(!result.mutation_started);
    assert(result.last_phase==ResultPhase::kNotStarted);
    assert(ops.journal.size()==1 && ops.journal.back()==JournalPhase::kManualReview);
    assert(ops.journal_previous.back()=="snapshot-5" && ops.journal_next.back()=="manual-from-5");
    assert(ValidDirectory(ops.state.canonical));
    assert(ValidMissing(ops.state.original));
    std::puts("PASS: unverified preflight blocks all directory mutations");
  }
  {
    FakeOperations ops;ops.fail_operation="journal-0";
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.lock_disposition==LockDisposition::kCallerMustRetain && ops.locked);
    assert(ops.journal.empty());
    assert(ops.trace.back()=="journal-0");
    std::puts("PASS: failed journal append is not followed by another append and lock remains held");
  }
  {
    FakeOperations ops;ops.fail_operation="rename-c-o";ops.fail_manual_journal=true;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.lock_disposition==LockDisposition::kCallerMustRetain);
    assert(ops.locked);
    std::puts("PASS: journal failure retains profile lock for recovery");
  }
  {
    FakeOperations ops;ops.locked=false;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kLockUnavailable);
    assert(result.lock_disposition==LockDisposition::kCallerMustRetain);
    assert(!ops.lock_verified && ops.locked==false);
    assert(ops.trace.size()==1 && ops.trace[0]=="verify-lock");
    std::puts("PASS: failed caller-lock verification prevents all mutations");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;bad.original_name="../outside";
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: invalid generated names rejected before lock or I/O");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;bad.profile_id="profile_1";
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: non-UUID profile binding rejected before native operations");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;bad.original_name=bad.profile_id;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: original-preserved entry cannot alias canonical profile name");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;bad.selected_name=bad.profile_id;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: selected-staged entry cannot alias canonical profile name");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;bad.selected_name=bad.original_name;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: original-preserved and selected-staged names cannot collide");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;bad.transaction_id=bad.original_name;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: transaction identifier cannot alias original-preserved entry");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;bad.transaction_id=bad.selected_name;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: transaction identifier cannot alias selected-staged entry");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;
    bad.complete.expected_previous_snapshot="snapshot-5";
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: completion journal edge must follow intent snapshot");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;
    bad.manual_before_intent.expected_previous_snapshot="stale-snapshot";
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: pre-intent manual journal edge must match current head");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;
    bad.manual_after_intent.expected_previous_snapshot="snapshot-5";
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: post-intent manual journal edge must follow intent snapshot");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;
    bad.manual_after_intent.next_snapshot=bad.complete.next_snapshot;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: completion and manual-review successors must be distinct");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;
    bad.manual_before_intent.next_snapshot=bad.complete.next_snapshot;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: pre-intent manual and completion snapshots cannot collide");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;
    bad.manual_before_intent.next_snapshot=bad.manual_after_intent.next_snapshot;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: pre-intent and post-intent manual snapshots cannot collide");
  }
  {
    FakeOperations ops;
    Binding bad=ops.binding;
    bad.manual_after_intent.next_snapshot=bad.intent.expected_previous_snapshot;
    const Result result=Run(ops,bad);
    assert(result.status==Status::kRejectedBeforeMutation);
    assert(ops.trace.empty());
    std::puts("PASS: post-intent manual snapshot cannot rewind to the pre-intent head");
  }
  {
    FakeOperations ops;ops.fail_inspection_number=2;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease);
    assert(ValidMissing(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ValidDirectory(ops.state.selected));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    std::puts("PASS: failed post-preservation inspection stops before selected promotion");
  }
  {
    FakeOperations ops;ops.fail_operation="rename-s-c";
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease);
    assert(ValidMissing(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ValidDirectory(ops.state.selected));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    std::puts("PASS: failed selected promotion retains original and selected directories");
  }
  {
    FakeOperations ops;ops.fail_inspection_number=3;
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMayRelease);
    assert(ValidDirectory(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ValidMissing(ops.state.selected));
    assert(ops.journal.back()==JournalPhase::kManualReview);
    std::puts("PASS: failed post-promotion inspection preserves both directory generations");
  }
  {
    FakeOperations ops;ops.fail_operation="journal-1";
    const Result result=Run(ops,ops.binding);
    assert(result.status==Status::kStoppedForManualReview);
    assert(result.mutation_started && result.lock_disposition==LockDisposition::kCallerMustRetain);
    assert(ValidDirectory(ops.state.canonical));
    assert(ValidDirectory(ops.state.original));
    assert(ValidMissing(ops.state.selected));
    assert(ops.journal.size()==1);
    assert(ops.trace.back()=="journal-1");
    std::puts("PASS: failed completion append retains lock and does not append a second record");
  }
  return 0;
}
