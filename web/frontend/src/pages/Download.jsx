import { Link } from 'react-router-dom'
import { useI18n } from '../lib/i18n'
import useTitle from '../lib/useTitle'

const ANDROID_APPS = [
  {
    role: 'Rider App',
    roleBn: 'রাইডার অ্যাপ',
    file: '/downloads/HiWayS-Rider-release.apk',
    filename: 'HiWayS-Rider-release.apk',
    size: '57 MB',
    desc: 'Book intercity shared pool, full-car private hire, and Rent-a-Car with live GPS tracking, 4-digit Pickup PIN, and digital WWS receipts.',
    descBn: 'ইন্টারসিটি শেয়ার্ড পুল, ফুল-কার প্রাইভেট ও রেন্ট-এ-কার বুক করুন — লাইভ GPS ট্র্যাকিং, ৪-ডিজিট পিকআপ PIN ও ডিজিটাল রিসিটসহ।',
  },
  {
    role: 'Driver App',
    roleBn: 'ড্রাইভার অ্যাপ',
    file: '/downloads/HiWayS-Driver-release.apk',
    filename: 'HiWayS-Driver-release.apk',
    size: '56 MB',
    desc: 'Browse the live passenger pool, counter-bid, switch highway routes, verify Pickup PINs, share live GPS, and track wallet earnings.',
    descBn: 'লাইভ প্যাসেঞ্জার পুল দেখুন, কাউন্টার-বিড করুন, রুট পরিবর্তন, পিকআপ PIN ভেরিফাই, লাইভ GPS ও ওয়ালেট ইনকাম ট্র্যাক করুন।',
  },
]

export default function Download() {
  const { lang } = useI18n()
  const isBn = lang === 'bn'
  useTitle(isBn ? 'অ্যাপ ডাউনলোড — HiWayS' : 'Download App — HiWayS')

  return (
    <section className="mx-auto max-w-6xl px-5 py-12 md:py-16">
      <div className="max-w-2xl">
        <span className="inline-flex items-center gap-2 rounded-full border border-moss-200 bg-white px-3.5 py-1 text-xs font-bold uppercase tracking-wider text-moss-700">
          {isBn ? 'মোবাইল অ্যাপ · Android ও iOS' : 'Mobile Apps · Android & iOS'}
        </span>
        <h1 className="mt-4 text-3xl font-extrabold tracking-tight text-moss-950 md:text-4xl">
          {isBn ? 'HiWayS মোবাইল অ্যাপ ডাউনলোড করুন' : 'Download HiWayS for Android & iOS'}
        </h1>
        <p className="mt-3 text-base text-moss-700">
          {isBn
            ? 'সরাসরি https://hiways.qasas.cloud সার্ভারের সাথে সিনক্রোনাইজড — ৬৪ জেলার OSRM রাউটিং, লাইভ GPS এবং ১২০Hz স্মুথ ম্যাপ।'
            : 'Pre-connected to https://hiways.qasas.cloud with 64-district Bangladesh OSRM routing, real-time WebSockets, live GPS, and 120 Hz smooth maps.'}
        </p>
      </div>

      <div className="mt-10 grid gap-6 lg:grid-cols-2">
        {/* Android APK Card */}
        <div className="flex min-w-0 flex-col rounded-3xl border border-moss-200 bg-white p-6 shadow-xs md:p-8">
          <div className="flex items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-moss-900 text-white">
                <svg viewBox="0 0 24 24" className="h-6 w-6" fill="currentColor" aria-hidden="true">
                  <path d="M17.6 9.48l1.84-3.18a.49.49 0 00-.18-.67.5.5 0 00-.68.18L16.7 9.04a11.35 11.35 0 00-9.4 0L5.42 5.81a.5.5 0 00-.68-.18.49.49 0 00-.18.67L6.4 9.48A10.76 10.76 0 001.5 18h21a10.76 10.76 0 00-4.9-8.52zM7.5 14.75a1 1 0 110-2 1 1 0 010 2zm9 0a1 1 0 110-2 1 1 0 010 2z" />
                </svg>
              </div>
              <div>
                <h2 className="text-xl font-bold text-moss-950">Android (APK)</h2>
                <p className="text-xs font-semibold text-moss-600">
                  {isBn ? 'সরাসরি ইনস্টলযোগ্য রিলিজ APK' : 'Direct installable release APKs'}
                </p>
              </div>
            </div>
            <span className="rounded-full bg-emerald-50 px-3 py-1 text-xs font-bold text-emerald-800">
              {isBn ? 'রেডি' : 'Ready'}
            </span>
          </div>

          <div className="mt-6 space-y-4">
            {ANDROID_APPS.map((app) => (
              <div key={app.filename} className="rounded-2xl border border-moss-100 bg-moss-50/70 p-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <h3 className="text-base font-bold text-moss-950">
                    {isBn ? app.roleBn : app.role}
                  </h3>
                  <span className="text-xs font-semibold text-moss-600">{app.size} · APK</span>
                </div>
                <p className="mt-1.5 text-sm text-moss-700">
                  {isBn ? app.descBn : app.desc}
                </p>
                <a
                  href={app.file}
                  download={app.filename}
                  className="mt-4 inline-flex w-full items-center justify-center gap-2 rounded-full bg-moss-900 px-5 py-2.5 text-sm font-bold text-white transition-colors hover:bg-moss-950"
                >
                  <svg viewBox="0 0 24 24" className="h-4 w-4" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
                    <path d="M12 3v12m0 0l-4-4m4 4l4-4M4 19h16" />
                  </svg>
                  {isBn ? `${app.roleBn} ডাউনলোড (.apk)` : `Download ${app.role} (.apk)`}
                </a>
              </div>
            ))}
          </div>

          <ol className="mt-5 list-decimal space-y-1 pl-5 text-xs text-moss-600">
            <li>{isBn ? 'পছন্দের APK ফাইলটি ডাউনলোড করুন (Rider বা Driver)।' : 'Download the Rider or Driver APK to your Android phone.'}</li>
            <li>{isBn ? 'ফাইলটি ওপেন করুন এবং প্রয়োজন হলে "Install unknown apps" অনুমতি দিন।' : 'Open the APK and allow "Install unknown apps" if prompted.'}</li>
            <li>{isBn ? 'অ্যাপ ওপেন করে আপনার HiWayS অ্যাকাউন্ট দিয়ে লগ ইন করুন।' : 'Launch the app and sign in with your HiWayS account.'}</li>
          </ol>
        </div>

        {/* iOS Card */}
        <div className="flex min-w-0 flex-col rounded-3xl border border-moss-200 bg-white p-6 shadow-xs md:p-8">
          <div className="flex items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-moss-950 text-white">
                <svg viewBox="0 0 24 24" className="h-6 w-6" fill="currentColor" aria-hidden="true">
                  <path d="M16.365 1.43c0 1.14-.493 2.27-1.177 3.08-.744.9-1.99 1.57-2.987 1.57-.12 0-.23-.02-.3-.03-.01-.06-.04-.22-.04-.39 0-1.15.572-2.27 1.206-2.98.804-.94 2.142-1.64 3.248-1.68.03.13.05.28.05.43zm4.565 15.71c-.03.07-.463 1.58-1.518 3.12-.945 1.34-1.94 2.71-3.43 2.71-1.517 0-1.9-.88-3.63-.88-1.698 0-2.302.91-3.67.91-1.377 0-2.332-1.26-3.428-2.8-1.287-1.82-2.323-4.63-2.323-7.28 0-4.28 2.797-6.55 5.552-6.55 1.448 0 2.675.95 3.6.95.865 0 2.222-1.01 3.902-1.01.613 0 2.886.06 4.374 2.19-.13.09-2.383 1.37-2.383 4.19 0 3.26 2.854 4.42 2.955 4.45z" />
                </svg>
              </div>
              <div>
                <h2 className="text-xl font-bold text-moss-950">iOS (iPhone & iPad)</h2>
                <p className="text-xs font-semibold text-moss-600">
                  {isBn ? 'তাৎক্ষণিক ওয়েব অ্যাপ (PWA) + নেটিভ Xcode বিল্ড' : 'Instant iPhone Web App (PWA) + Native Xcode Build'}
                </p>
              </div>
            </div>
            <span className="rounded-full bg-sand-100 px-3 py-1 text-xs font-bold text-moss-900">
              iOS
            </span>
          </div>

          <div className="mt-6 space-y-4">
            <div className="rounded-2xl border border-moss-100 bg-moss-50/70 p-4">
              <h3 className="text-base font-bold text-moss-950">
                {isBn ? '১. এখনই iPhone-এ ইনস্টল করুন (Safari PWA)' : '1. Install Instantly on iPhone (Safari PWA)'}
              </h3>
              <p className="mt-1.5 text-sm text-moss-700">
                {isBn
                  ? 'App Store ছাড়াই iPhone হোম স্ক্রিনে HiWayS যোগ করুন — সম্পূর্ণ Rider ও Driver ফিচার, লাইভ GPS ও চ্যাটসহ।'
                  : 'Add HiWayS directly to your iPhone Home Screen with full Rider & Driver flows, live GPS, real-time bids, and digital receipts.'}
              </p>
              <ol className="mt-3 list-decimal space-y-1 pl-5 text-xs font-medium text-moss-700">
                <li>{isBn ? 'iPhone-এর Safari ব্রাউজারে hiways.qasas.cloud ওপেন করুন।' : 'Open hiways.qasas.cloud in Safari on your iPhone.'}</li>
                <li>{isBn ? 'নিচের Share আইকনে (↑) ট্যাপ করুন।' : 'Tap the Share button at the bottom of Safari.'}</li>
                <li>{isBn ? '"Add to Home Screen" সিলেক্ট করে Add চাপুন।' : 'Choose "Add to Home Screen" and tap Add.'}</li>
              </ol>
              <Link
                to="/login"
                className="mt-4 inline-flex w-full items-center justify-center gap-2 rounded-full border border-moss-300 bg-white px-5 py-2.5 text-sm font-bold text-moss-950 transition-colors hover:bg-moss-100"
              >
                {isBn ? 'ওয়েব অ্যাপে লগ ইন করুন' : 'Open Web App on iPhone'}
              </Link>
            </div>

            <div className="rounded-2xl border border-moss-100 bg-sand-50/60 p-4">
              <h3 className="text-base font-bold text-moss-950">
                {isBn ? '২. নেটিভ iOS অ্যাপ (Xcode পার্সোনাল ডিভাইস)' : '2. Native iOS App (Personal Device via Xcode)'}
              </h3>
              <p className="mt-1.5 text-sm text-moss-700">
                {isBn
                  ? 'Apple-এর সিকিউরিটি নীতির কারণে iPhone-এ .apk ইনস্টল করা যায় না এবং .ipa-এর জন্য Apple Signing লাগে। Mac-এ Xcode দিয়ে সরাসরি USB-তে ইনস্টল করার জন্য নেটিভ Flutter iOS প্রজেক্ট প্রস্তুত আছে।'
                  : 'iOS requires Apple code-signing (iPhones cannot install .apk files). Both native Flutter iOS workspaces (Rider & Driver) are pre-configured for https://hiways.qasas.cloud and ready to run via USB in Xcode.'}
              </p>
              <code className="mt-3 block overflow-x-auto break-all rounded-xl bg-moss-950 px-3.5 py-2.5 text-xs text-moss-100">
                open mobile/hiways_rider/ios/Runner.xcworkspace
              </code>
            </div>
          </div>
        </div>
      </div>
    </section>
  )
}
