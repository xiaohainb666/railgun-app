# Shizuku is reached through a private static method invoked by reflection
# from MainActivity (Shizuku.newProcess), and the provider is instantiated by
# the system.  R8 is currently disabled for release, but keep these rules so a
# future minify change does not silently break the shell bridge.
-keep class rikka.shizuku.Shizuku { *; }
-keep class rikka.shizuku.ShizukuRemoteProcess { *; }
-keep class rikka.shizuku.ShizukuProvider { *; }
-keep class moe.shizuku.** { *; }
