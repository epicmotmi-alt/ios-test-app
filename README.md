# حصن — Hissn

تطبيق iOS شخصي للأمن السيبراني يعمل بالكامل دون اتصال، بواجهة عربية RTL ووضع داكن أنيق.

An offline personal cybersecurity toolkit and encrypted vault for iOS, built with
pure SwiftUI and native Apple frameworks only — zero third-party dependencies.

## المزايا

- **الخزنة المشفرة**: حماية بـ Face ID / Touch ID، تشفير AES-GCM عبر CryptoKit،
  ومفتاح محفوظ في Keychain. قفل تلقائي عند مغادرة التطبيق، ونسخ آمن يمسح
  الحافظة بعد 30 ثانية.
- **مختبر كلمات المرور**: مولّد كلمات مرور وعبارات مرور آمن تشفيريًا، ومحلّل
  قوة وإنتروبيا مع تقدير زمن الكسر دون اتصال.
- **أدوات الفحص والتشفير**: تجزئة SHA-256 / SHA-512 / MD5 مع مقارنة،
  ترميز وفك Base64 وURL وHex، فاحص JWT محلي، وحاسبة شبكات IPv4 الفرعية.
- **ماسح QR الآمن**: يفحص محتوى الرمز ويحذّر من الروابط المشبوهة قبل فتحها،
  مع قائمة حماية شخصية تفاعلية بمؤشر تقدّم.

## البناء

يُبنى التطبيق عبر GitHub Actions على macOS (XcodeGen + xcodebuild) دون توقيع،
ويُنشر ملف IPA في Releases ليوقّعه مالك الجهاز بشهادته الخاصة قبل التثبيت.

- iOS 16.0+
- SwiftUI + CryptoKit + LocalAuthentication + AVFoundation
- لا صلاحيات مقيدة (لا إشعارات دفع، لا iCloud، لا HealthKit)
