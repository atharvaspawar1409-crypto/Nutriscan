# ML Kit text recognition: the app bundles only the Latin model. The plugin also refers to
# the Chinese, Devanagari, Japanese and Korean models, which are not included, so tell R8
# those classes are intentionally missing.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
