# گرفتن APK از فورک خودت (سریع‌ترین راه)

CI این ریپو روی هر پوش به شاخه `main` خودش APK اندروید می‌سازه؛ لازم نیست
روی گوشی یا کامپیوترت چیزی نصب کنی.

## ۱) تغییرات رو پوش کن

توی پوشه ریپو:

```bash
git add aetherproject android/aether-vpn/src/main/jni/hev-socks5-tunnel \
  lib/data/models/v2ray_config.dart lib/data/models/sni_scan.dart \
  lib/data/services/settings_store.dart \
  lib/presentation/providers/v2ray_providers.dart \
  lib/presentation/screens/v2ray_screen.dart \
  lib/presentation/screens/settings_screen.dart \
  test/v2ray_config_test.dart CORE_UPGRADE_NOTES.md BUILD_APK.md
git commit -m "cores: aether v2.5.0, hev 2.21.0; v2ray import + SNI spoofing UI"
git push origin main
```

## ۲) APK دیباگ (سریع‌ترین)

- پوش به `main` خودش ورک‌فلوی **CI** رو اجرا می‌کنه (analyze + تست +
  بیلد اندروید arm64).
- توی گیت‌هاب برو: **Actions ← CI ← آخرین اجرا ← پایین صفحه Artifacts**
  ← دانلود **oblivion-android-arm64-debug** (داخلش `app-debug.apk` هست).
- آرتیفکت ۱۴ روز می‌مونه.

نکته: اگه فقط فایل `.md` عوض شده باشه CI اجرا نمی‌شه؛ پوش بالا کد هم
داره، پس اجرا می‌شه.

## ۳) APK ریلیز (همه معماری‌ها)

- **Actions ← Release ← Run workflow** (دکمه دستی)، یا یه تگ `v*` پوش کن.
- خروجی‌ها توی Artifacts همون اجرا: `oblivion-android-arm64-v8a`،
  `oblivion-android-armeabi-v7a`، `oblivion-android-x86_64` و
  `oblivion-android-universal`.
- برای گوشی‌های معمولی arm64-v8a کافیه؛ اگه شک داری universal رو بگیر.
- کلید امضا لازم نیست؛ بدون سکرت‌ها با کلید دیباگ امضا می‌شه و نصب
  می‌شه (فقط آپدیت روی نسخه رسمی نمی‌شینه، باید اول اونو پاک کنی).
- تگ `v*` علاوه بر آرتیفکت، ریلیز عمومی هم منتشر می‌کنه.

## وضعیت قابلیت‌ها در این نسخه

- هسته Aether به v2.5.0 و hev-socks5-tunnel به 2.21.0 آپدیت شدن.
- صفحه «V2Ray & SNI» توی تنظیمات: ایمپورت کانفیگ vmess/vless/trojan
  (تکی، چندتایی یا اشتراک base64)، انتخاب و حذف کانفیگ، انتخاب SNI
  جعلی که هم روی کانفیگ اعمال می‌شه هم با `--masque-sni` به Aether
  داده می‌شه.
- هسته sing-box هنوز داخل برنامه نیست؛ کانفیگ‌های V2Ray فعلاً ذخیره و
  انتخاب می‌شن و اتصال باهاشون مرحله بعده. Fake GPS و اسکنر SNI/اندپوینت
  هم هنوز نیومدن.
