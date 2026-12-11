import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DART_TEST = ROOT / "test/core/database/profile_database_operation_gate_test.dart"
GATE = ROOT / "lib/core/database/profile_database_operation_gate.dart"


class ProfileDatabaseLifecycleRegressionTests(unittest.TestCase):
    def test_close_waits_for_all_active_operations(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("waits for every active operation before closing", source)
        self.assertIn("expect(gate.activeOperations, 2)", source)
        self.assertIn("expect(gate.activeOperations, 1)", source)

    def test_failed_operation_still_drains_before_native_close(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("failed in-flight operation still releases its slot before close", source)
        self.assertIn("injected failure while closing", source)

    def test_native_close_failure_can_be_retried_without_reopening_gate(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("native close failure leaves the gate closed to work but allows close retry", source)
        self.assertIn("expect(gate.isClosing, isTrue)", source)
        self.assertIn("expect(gate.isClosed, isFalse)", source)
        self.assertIn("expect(gate.isClosed, isTrue)", source)


    def test_failed_profile_provisioning_keeps_error_and_offers_retry(self):
        screen = (ROOT / "lib/features/profiles/presentation/profiles_screen.dart").read_text(encoding="utf-8")
        create_handler = screen.split("Future<void> _create() async {", 1)[1]
        failure_path = create_handler.split("    } catch (error) {", 1)[1].split("\n  }\n\n  @override", 1)[0]
        self.assertLess(failure_path.index("await _load();"), failure_path.index("_error = 'Profile creation failed:"))
        self.assertIn("_retryProfile = retryProfile", failure_path)
        self.assertIn("Retry opening ${_retryProfile!.name}", screen)
        self.assertIn("onPressed: _working", screen)
        self.assertIn("() => _select(_retryProfile!)", screen)

    def test_gate_clears_close_future_only_after_attempt_finishes(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("identical(_closeOperation, tracked)", source)
        self.assertIn("_closeOperation = null", source)
        self.assertIn("if (_closing || _closed)", source)


    def test_profile_create_verifies_master_password_before_any_mutation(self):
        screen = (ROOT / "lib/features/profiles/presentation/profiles_screen.dart").read_text(encoding="utf-8")
        create_handler = screen.split("Future<void> _create() async {", 1)[1]
        create_body = create_handler.split("\n  @override", 1)[0]
        verify = create_body.index("scope.credentials.verify(password)")
        recovery = create_body.index("scope.passwordRotation.recoverBeforeProfileUnlock()")
        register = create_body.index("scope.registry.create(name: name)")
        provision = create_body.index("scope.provisioner.create(")
        replace = create_body.index("scope.databaseSession.replaceActiveWithCreatedHandle(handle)")
        self.assertLess(verify, recovery)
        self.assertLess(verify, register)
        self.assertLess(register, provision)
        self.assertLess(provision, replace)
        self.assertNotIn("scope.databaseSession.closeAll()", create_body)
        self.assertIn("Master password is incorrect.", create_body)


    def test_profile_create_preserves_new_handle_while_switching_from_current_database(self):
        screen = (ROOT / "lib/features/profiles/presentation/profiles_screen.dart").read_text(encoding="utf-8")
        create_handler = screen.split("Future<void> _create() async {", 1)[1]
        create_body = create_handler.split("\n  @override", 1)[0]
        provision = create_body.index("scope.provisioner.create(")
        replace = create_body.index("scope.databaseSession.replaceActiveWithCreatedHandle(handle)")
        self.assertLess(provision, replace)
        self.assertNotIn("scope.databaseSession.closeAll()", create_body)
        self.assertIn("If creation fails, the user's active database is still open.", create_body)
        self.assertIn("session controller retains ownership of both", create_body)


    def test_factory_close_all_retains_native_handle_when_close_fails(self):
        source = (ROOT / "lib/core/database/sqlcipher_profile_database_factory.dart").read_text(encoding="utf-8")
        close_all = source.split("Future<void> _closeAllAndWaitForOpening() async {", 1)[1].split("\n  }\n}", 1)[0]
        self.assertIn("_openHandles.entries.toList(growable: false)", close_all)
        self.assertNotIn("_openHandles.clear()", close_all)
        self.assertLess(close_all.index("await handle.close()"), close_all.index("_openHandles.remove(entry.key)"))
        self.assertIn("if (identical(_openHandles[entry.key], handle))", close_all)
        self.assertIn("catch (error)", close_all)

    def test_factory_create_does_not_detach_existing_handle_before_close(self):
        source = (ROOT / "lib/core/database/sqlcipher_profile_database_factory.dart").read_text(encoding="utf-8")
        start = source.index("Future<void> createEmpty(ProfileId profileId")
        end = source.index("Future<void> delete(ProfileId profileId", start)
        create = source[start:end]
        self.assertIn("final existing = _openHandles[id]", create)
        self.assertLess(create.index("await existing.close()"), create.index("_openHandles.remove(id)"))
        self.assertIn("identical(_openHandles[id], existing)", create)

    def test_factory_delete_preserves_handle_when_native_close_fails(self):
        source = (ROOT / "lib/core/database/sqlcipher_profile_database_factory.dart").read_text(encoding="utf-8")
        delete = source.split("Future<void> delete(ProfileId profileId) async {", 1)[1].split("\n  }", 1)[0]
        self.assertIn("final existing = _openHandles[id]", delete)
        self.assertLess(delete.index("await existing.close()"), delete.index("_openHandles.remove(id)"))
        self.assertLess(delete.index("await existing.close()"), delete.index("cipher.deleteDatabase"))
        self.assertIn("identical(_openHandles[id], existing)", delete)


if __name__ == "__main__":
    unittest.main()
