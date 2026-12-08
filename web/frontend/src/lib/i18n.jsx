import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react'

const LANG_KEY = 'hiways_lang'

const DICT = {
  en: {
    'nav.services': 'Services',
    'nav.about': 'About us',
    'nav.contact': 'Contact',
    'nav.rent': 'Rent a car',
    'nav.download': 'Download',
    'nav.login': 'Log in',
    'nav.signup': 'Sign up',
    'nav.logout': 'Log out',
    'nav.account': 'Account',
    'nav.notifications': 'Notifications',
    'nav.admin': 'Admin',
    'mode.rider': 'Rider',
    'mode.driver': 'Driver',
    'rider.book': 'Book Ride',
    'rider.active': 'Active Trip',
    'rider.rent': 'Rent a Car',
    'rider.history': 'History',
    'rider.places': 'Saved Places',
    'rider.payments': 'Wallet & Pay',
    'driver.home': 'Overview',
    'driver.pool': 'Passenger Pool',
    'driver.ride': 'Active Ride',
    'driver.rentals': 'Rentals',
    'driver.corridors': 'Corridors',
    'driver.vehicle': 'Vehicle & ID',
    'driver.earnings': 'Wallet',
    'status.online': 'Live',
    'status.connecting': 'Connecting',
    'status.offline': 'Offline',
    'hero.tagline1': 'Share the highway.',
    'hero.tagline2': 'Name your fare.',
    'hero.subtitle': 'Post your intercity trip with your own price. Drivers already travelling your way bid for it, and you only ever pay for the road you actually use.',
    'hero.cta.ride': 'Request a ride',
    'hero.cta.drive': 'Drive with HiWayS',
    'trip.shared': 'Shared Pool',
    'trip.private': 'Full-Car Private',
    'trip.rental': 'Rent-a-Car',
    'sos.title': 'Emergency SOS',
    'sos.call999': 'Call 999 National Emergency',
    'common.loading': 'Loading...',
    'common.cancel': 'Cancel',
    'common.save': 'Save',
    'common.retry': 'Retry',
  },
  bn: {
    'nav.services': 'সেবাসমূহ',
    'nav.about': 'আমাদের সম্পর্কে',
    'nav.contact': 'যোগাযোগ',
    'nav.rent': 'রেন্ট-এ-কার',
    'nav.download': 'ডাউনলোড',
    'nav.login': 'লগ ইন',
    'nav.signup': 'সাইন আপ',
    'nav.logout': 'লগ আউট',
    'nav.account': 'অ্যাকাউন্ট',
    'nav.notifications': 'নোটিফিকেশন',
    'nav.admin': 'অ্যাডমিন',
    'mode.rider': 'যাত্রী',
    'mode.driver': 'ড্রাইভার',
    'rider.book': 'রাইড বুক',
    'rider.active': 'চলমান ট্রিপ',
    'rider.rent': 'রেন্ট-এ-কার',
    'rider.history': 'ইতিহাস',
    'rider.places': 'সংরক্ষিত স্থান',
    'rider.payments': 'ওয়ালেট ও পেমেন্ট',
    'driver.home': 'ড্যাশবোর্ড',
    'driver.pool': 'প্যাসেঞ্জার পুল',
    'driver.ride': 'চলমান রাইড',
    'driver.rentals': 'রেন্টাল',
    'driver.corridors': 'রুট করিডোর',
    'driver.vehicle': 'গাড়ি ও ভেরিফিকেশন',
    'driver.earnings': 'ওয়ালেট ও আয়',
    'status.online': 'লাইভ',
    'status.connecting': 'সংযোগ হচ্ছে',
    'status.offline': 'অফলাইন',
    'hero.tagline1': 'হাইওয়ে শেয়ার করুন।',
    'hero.tagline2': 'ভাড়া নিজে ঠিক করুন।',
    'hero.subtitle': 'নিজের পছন্দের ভাড়ায় আন্তঃজেলা ট্রিপ পোস্ট করুন। আপনার রুটের ড্রাইভাররা বিড করবেন, আর আপনি শুধু নিজের ব্যবহৃত পথের ভাড়া দেবেন।',
    'hero.cta.ride': 'রাইড রিকোয়েস্ট করুন',
    'hero.cta.drive': 'হাইওয়েজে ড্রাইভ করুন',
    'trip.shared': 'শেয়ার্ড পুল',
    'trip.private': 'ফুল-কার প্রাইভেট',
    'trip.rental': 'রেন্ট-এ-কার',
    'sos.title': 'জরুরি SOS',
    'sos.call999': '৯৯৯ জরুরি সেবায় কল করুন',
    'common.loading': 'লোড হচ্ছে...',
    'common.cancel': 'বাতিল',
    'common.save': 'সংরক্ষণ',
    'common.retry': 'আবার চেষ্টা করুন',
  },
}

const I18nContext = createContext({ lang: 'en', setLang: () => {}, toggleLang: () => {}, t: (k, f) => f || k })

export function I18nProvider({ children }) {
  const [lang, setLangState] = useState(() => {
    try {
      const saved = localStorage.getItem(LANG_KEY)
      return saved === 'bn' ? 'bn' : 'en'
    } catch {
      return 'en'
    }
  })

  const setLang = useCallback((next) => {
    const val = next === 'bn' ? 'bn' : 'en'
    setLangState(val)
    try { localStorage.setItem(LANG_KEY, val) } catch { /* private mode */ }
  }, [])

  const toggleLang = useCallback(() => {
    setLang(lang === 'en' ? 'bn' : 'en')
  }, [lang, setLang])

  useEffect(() => {
    document.documentElement.lang = lang
  }, [lang])

  const t = useCallback((key, fallback) => DICT[lang]?.[key] ?? DICT.en[key] ?? fallback ?? key, [lang])

  const value = useMemo(() => ({ lang, setLang, toggleLang, t }), [lang, setLang, toggleLang, t])
  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>
}

export const useI18n = () => useContext(I18nContext)

export function LangToggle({ className = '' }) {
  const { lang, toggleLang } = useI18n()
  return (
    <button
      type="button"
      onClick={toggleLang}
      aria-label={lang === 'en' ? 'Switch to Bangla' : 'Switch to English'}
      className={`inline-flex items-center gap-1 rounded-full border border-moss-200 bg-white px-2.5 py-1 text-xs font-bold text-moss-800 transition-colors hover:bg-moss-100 ${className}`}
    >
      <span className={lang === 'en' ? 'text-moss-950' : 'text-moss-400'}>EN</span>
      <span className="text-moss-300">/</span>
      <span className={lang === 'bn' ? 'text-moss-950' : 'text-moss-400'}>বাংলা</span>
    </button>
  )
}
