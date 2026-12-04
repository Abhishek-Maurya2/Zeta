# Keep RoomDatabase & WorkManager generated implementations and constructors
-keep class * extends androidx.room.RoomDatabase {
    <init>();
}
-keep class androidx.work.impl.WorkDatabase_Impl {
    <init>(...);
    *;
}
-keep class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class * extends androidx.startup.Initializer {
    <init>();
}

# Keep Zeta native widget, notification, and worker entrypoints
-keep class com.abhishek.zeta.zeta.BackgroundSyncWorker { *; }
-keep class com.abhishek.zeta.zeta.MainActivity { *; }
-keep class com.abhishek.zeta.zeta.TasksWidgetProvider { *; }
-keep class com.abhishek.zeta.zeta.TasksWidgetRemoteViewsService { *; }
-keep class com.abhishek.zeta.zeta.PomodoroWidgetProvider { *; }
-keep class com.abhishek.zeta.zeta.PomodoroNotificationService { *; }
-keep class com.abhishek.zeta.zeta.PomodoroNotificationReceiver { *; }
