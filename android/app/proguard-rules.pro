# Rhino runs YouTube's player JavaScript on the device; keep it whole and quiet about the
# desktop-only classes it references but never uses on Android.
-keep class org.mozilla.javascript.** { *; }
-dontwarn org.mozilla.javascript.**
-dontwarn java.beans.**
-dontwarn javax.script.**
-dontwarn org.mozilla.javascript.xml.**
