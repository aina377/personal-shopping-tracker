# google_mlkit_text_recognition lists the optional Chinese, Japanese, Korean and
# Devanagari recognisers in its code, but the app only bundles the Latin one.
# Without these lines R8 stops the release build on the missing classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
