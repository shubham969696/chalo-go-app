# Chalo Go — असली सर्वर कनेक्शन गाइड (Render.com + Firebase Phone Auth + Razorpay)

यह गाइड आपको ऐप को **असली इंटरनेट HTTPS सर्वर**, **असली Firebase Phone OTP**, और **असली Razorpay UPI/Card पेमेंट** से जोड़ने के हर कदम बताती है।

---

## क्या-क्या कोड में पहले ही तैयार कर दिया गया है

| हिस्सा | फ़ाइलें | स्थिति |
|---|---|---|
| **Render.com Docker + Blueprint** | `backend/Dockerfile`, `backend/.dockerignore`, `render.yaml`, `backend/.env.production.example` | तैयार |
| **Firebase Phone Auth (सर्वर सत्यापन)** | `backend/src/utils/firebase.js`, `POST /api/auth/firebase-login` | तैयार (RS256 क्रिप्टोग्राफ़िक जाँच) |
| **Razorpay पेमेंट + Webhook** | `backend/src/utils/razorpay.js`, `/api/payments/razorpay/order`, `/api/payments/razorpay/verify`, `/api/payments/razorpay/webhook` | तैयार (HMAC-SHA256 + idempotency) |
| **Flutter ऐप सर्वर सेटिंग** | `chalo_go/lib/services/api_service.dart`, `chalo_go/lib/screens/login_screen.dart` | तैयार (`--dart-define=API_BASE_URL` + Login पर Server URL बटन) |
| **Live APK बिल्ड स्क्रिप्ट** | `scripts/build_release_apk.sh` | तैयार |

---

## चरण 1 — कोड GitHub पर डालें
1. GitHub पर एक **Private** रिपॉजिटरी बनाएँ (जैसे `chalo-go-app`)।
2. प्रोजेक्ट फ़ोल्डर में यह चलाएँ:
   ```bash
   git init
   git add .
   git commit -m "Chalo Go production ready backend & app"
   git branch -M main
   git remote add origin https://github.com/<USERNAME>/chalo-go-app.git
   git push -u origin main
   ```
   > ध्यान दें: `backend/.env` और कोई भी गुप्त कुंजी (secret key) GitHub पर **कभी अपलोड न करें**।

---

## चरण 2 — Render.com पर Backend लाइव करें
1. [render.com](https://render.com) पर अकाउंट बनाएँ और GitHub जोड़ें।
2. **New + → Blueprint** चुनें और अपनी `chalo-go-app` रिपॉजिटरी चुनें — Render खुद `render.yaml` पढ़ लेगा।
   - **Region:** `Singapore` (भारत से सबसे तेज़)।
   - **Disk:** `Starter` प्लान पर `/var/data` Persistent Disk जुड़ता है ताकि रीस्टार्ट पर डेटा सुरक्षित रहे।
3. Render **Environment Variables** में ये 4 मान भरें:
   - `FIREBASE_PROJECT_ID` → Firebase Console से Project ID
   - `RAZORPAY_KEY_ID` → Razorpay Dashboard → API Keys
   - `RAZORPAY_KEY_SECRET` → Razorpay Dashboard → API Keys
   - `RAZORPAY_WEBHOOK_SECRET` → Razorpay Dashboard → Webhooks
4. Deploy पूरा होने पर आपको अपना **पक्का HTTPS URL** मिलेगा, जैसे:
   ```
   https://chalo-go-api.onrender.com
   ```
5. ब्राउज़र में जाँचें: `https://chalo-go-api.onrender.com/api/health` → `{"ok":true,...}` दिखना चाहिए।

---

## चरण 3 — Firebase Phone Auth सेट करें
1. [console.firebase.google.com](https://console.firebase.google.com) पर नया प्रोजेक्ट बनाएँ।
2. **Authentication → Sign-in method → Phone** को Enable करें।
3. **Android App** जोड़ें (Package Name: **`com.chalogo.app`**) और अपना SHA-1 / SHA-256 fingerprint डालें।
4. प्राप्त **`google-services.json`** को `chalo_go/android/app/google-services.json` में रखें।
5. अपना **Project ID** Render के `FIREBASE_PROJECT_ID` में सेव करें।
6. Flutter ऐप में Firebase SDK जोड़ने के लिए अगला कदम: `firebase_core` और `firebase_auth` पैकेज जोड़ें (क्लाइंट OTP स्क्रीन से `idToken` लेकर पहले से बने `api.firebaseLogin(idToken: ...)` को कॉल करें)।

---

## चरण 4 — Razorpay लाइव / टेस्ट पेमेंट सेट करें
1. [dashboard.razorpay.com](https://dashboard.razorpay.com) पर लॉगिन करें। *(पहले Test Mode में जाँचें, KYC पूरे होने पर Live Mode चालू करें।)*
2. **Account & Settings → API Keys → Generate Key** से `Key ID` और `Key Secret` निकालें और Render में डालें।
3. **Account & Settings → Webhooks → Add New Webhook**:
   - **URL:** `https://chalo-go-api.onrender.com/api/payments/razorpay/webhook`
   - **Secret:** एक मजबूत रैंडम पासवर्ड बनाएँ और वही मान Render के `RAZORPAY_WEBHOOK_SECRET` में डालें।
   - **Active Events:** `payment.captured` और `order.paid` चुनें।
4. Flutter ऐप में `razorpay_flutter` जोड़कर पहले से बने `api.createRazorpayOrder(...)` और `api.verifyRazorpayPayment(...)` को Checkout से जोड़ें।

---

## चरण 5 — अपने असली सर्वर URL के साथ Android APK बनाएँ
Render URL मिलते ही बस यह एक कमांड चलाएँ:
```bash
./scripts/build_release_apk.sh https://chalo-go-api.onrender.com
```
तैयार APK यहाँ मिलेगा:
`chalo_go/build/app/outputs/flutter-apk/app-release.apk`

> **Play Store लॉन्च से पहले:**
> - `android/app/src/main/AndroidManifest.xml` में `android:usesCleartextTraffic="false"` करें (केवल HTTPS)।
> - `debug` signing key की जगह अपनी असली Release Keystore बनाएँ।
> - `backend/.env` / Render में `EXPOSE_DEV_OTP=false`, `AUTH_MODE=firebase`, और `PAYMENT_MODE=razorpay` ही रखें।
