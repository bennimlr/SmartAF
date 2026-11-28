# JavaScript bridges are called by name from the web pages
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
