# TerraMag

تطبيق Flutter لمسح المجال المغناطيسي (حساس ESP32 + RM3100) عبر **البلوتوث الكلاسيكي (SPP)**.
Flutter app for magnetic gradiometer surveys over **Bluetooth Classic (SPP)**.

## البناء على GitHub / Build on GitHub
1. أنشئ مستودعًا جديدًا (Repository) وارفع **محتويات** هذا المجلد كما هي، بما فيها المجلد المخفي `.github`.
   Create a new repository and upload the **contents** of this folder, including the hidden `.github` folder.
2. افتح **Actions ← Build TerraMag APK ← Run workflow**.
3. بعد النجاح نزّل `terramag-apk` من قسم Artifacts وثبّت الـ APK.

مجلد أندرويد يُولَّد تلقائيًا أثناء البناء (لا حاجة لرفعه).
The Android folder is generated during the build (do not upload it).

## الأيقونة / Icon
الأيقونة مضمّنة في `tool/icon.png.b64`. لاستبدالها ارفع صورة مربعة باسم `icon.png` في جذر المستودع.
The icon is embedded in `tool/icon.png.b64`. To replace it, add a square `icon.png` to the repository root.

## الاستخدام / Use
1. اقرن الحساس **TerraMag_Sensor** من إعدادات البلوتوث في الهاتف (PIN: 1234 أو 0000).
   Pair **TerraMag_Sensor** in the phone's Bluetooth settings (PIN 1234 or 0000).
2. افتح التطبيق ← اتصال ← اضغط على الحساس.
3. اضغط **TRIG** على الحساس عند كل نقطة؛ يسجّلها التطبيق ويؤكدها تلقائيًا.

## الهيكل / Layout
- `lib/` كود Dart (الشاشات والمعالجة والبلوتوث والذكاء الاصطناعي)
- `tool/` سكربتات البناء: الجسر الأصلي للبلوتوث، والأيقونات، والصلاحيات
- `pubspec.yaml` تبعيات المشروع
