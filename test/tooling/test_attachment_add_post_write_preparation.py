from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()
ADD_START = SOURCE.index("Future<void> add({")
ADD_END = SOURCE.index("Future<Uint8List> read(", ADD_START)
ADD = SOURCE[ADD_START:ADD_END]


class AttachmentAddPostWritePreparationTests(unittest.TestCase):
    def test_random_id_and_timestamp_are_prepared_before_destination_write(self):
        id_position = ADD.index("final id = _randomId();")
        timestamp_position = ADD.index("final createdAt = DateTime.now().toUtc().toIso8601String();")
        write_position = ADD.index("await destination.writeAsBytes(payload, flush: true);")
        self.assertLess(id_position, write_position)
        self.assertLess(timestamp_position, write_position)

    def test_database_cleanup_handler_is_entered_immediately_after_write_scope(self):
        write_try = ADD.index("try {\n        await destination.writeAsBytes(payload, flush: true);")
        write_catch = ADD.index("} catch (_) {", write_try)
        write_rethrow = ADD.index("rethrow;", write_catch)
        database_try = ADD.index("try {\n        // The attachment row and its audit event", write_rethrow)
        self.assertLess(write_try, write_catch)
        self.assertLess(write_catch, write_rethrow)
        self.assertGreater(database_try, write_rethrow)

    def test_no_random_or_timestamp_preparation_occurs_between_write_and_db_try(self):
        write_position = ADD.index("await destination.writeAsBytes(payload, flush: true);")
        db_try = ADD.index("try {\n        // The attachment row and its audit event", write_position)
        gap = ADD[write_position:db_try]
        self.assertNotIn("_randomId()", gap)
        self.assertNotIn("DateTime.now()", gap)

    def test_existing_partial_write_cleanup_remains(self):
        write_position = ADD.index("await destination.writeAsBytes(payload, flush: true);")
        catch_position = ADD.index("} catch (_) {", write_position)
        cleanup_position = ADD.index("await _bestEffortDeleteReceiptFile(destination);", catch_position)
        rethrow_position = ADD.index("rethrow;", cleanup_position)
        self.assertLess(write_position, catch_position)
        self.assertLess(catch_position, cleanup_position)
        self.assertLess(cleanup_position, rethrow_position)


if __name__ == "__main__":
    unittest.main()
