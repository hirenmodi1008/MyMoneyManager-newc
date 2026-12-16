# Required by sqflite_sqlcipher when Android release code shrinking is enabled.
-keep class net.sqlcipher.** { *; }

# JNI adapter resolves these private callbacks by their exact JVM names.
-keepclassmembers class com.hirenmodi1008.mymoneymanager.MainActivity {
    private native long[] nativeRunReceiptsDirectoryTransaction(...);
    private native long[] nativeVerifyHeldProfileLockDescriptor(...);
    private boolean appendDurableJournal(...);
    private long[] inspectReceiptsDirectoryEntriesDescriptorRelative(...);
    private long[] renameReceiptsDirectoryNoReplaceWithHeldLock(...);
}
