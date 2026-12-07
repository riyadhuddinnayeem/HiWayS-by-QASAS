import 'package:flutter/foundation.dart';

class HiwaysI18n extends ChangeNotifier {
  String _lang = 'en';

  String get lang => _lang;
  bool get isBn => _lang == 'bn';

  void setLang(String code) {
    final next = code == 'bn' ? 'bn' : 'en';
    if (_lang == next) return;
    _lang = next;
    notifyListeners();
  }

  void toggle() => setLang(_lang == 'en' ? 'bn' : 'en');

  String t(String key) {
    final table = _lang == 'bn' ? _bn : _en;
    return table[key] ?? _en[key] ?? key;
  }

  static const Map<String, String> _en = {
    'app_rider': 'HiWayS Rider',
    'app_driver': 'HiWayS Driver',
    'login': 'Sign In',
    'signup': 'Create Account',
    'email_tab': 'Email / Password',
    'otp_tab': 'Phone OTP',
    'forgot_pw': 'Forgot password?',
    'send_otp': 'Send OTP',
    'verify_otp': 'Verify & Sign In',
    'book': 'Book',
    'active': 'Active',
    'rent': 'Rent',
    'history': 'History',
    'account': 'Account',
    'home': 'Home',
    'pool': 'Pool',
    'ride': 'Ride',
    'earnings': 'Earnings',
    'shared_pool': 'Shared Pool',
    'private_full': 'Full-Car Private',
    'pickup': 'Pickup',
    'dropoff': 'Drop-off',
    'fair_fare': 'Fair Fare',
    'your_offer': 'Your Offer (BDT)',
    'post_request': 'Post Ride Request',
    'accept': 'Accept',
    'reject': 'Reject',
    'counter': 'Counter-Bid',
    'pickup_pin': 'Pickup PIN',
    'verify_pin': 'Verify Pickup PIN',
    'chat': 'Chat',
    'call': 'Call',
    'share_trip': 'Share Live Trip',
    'sos': 'SOS Emergency',
    'wallet': 'Wallet',
    'credit_limit': 'Cash Commission Limit',
    'verification_required': 'Driver Verification Required',
    'biometric_lock': 'Biometric App Lock',
    'language': 'Language',
    'logout': 'Sign Out',
    'women_only': 'Women-Only Co-Riders (Verified Driver)',
    'family_only': 'Family-Only Pool',
    'any_pool': 'Open Shared Pool',
    'offline_queue': 'Offline GPS Queue',
    'live': 'Live',
    'offline': 'Offline',
  };

  static const Map<String, String> _bn = {
    'app_rider': 'হাইওয়েজ রাইডার',
    'app_driver': 'হাইওয়েজ ড্রাইভার',
    'login': 'সাইন ইন',
    'signup': 'অ্যাকাউন্ট তৈরি করুন',
    'email_tab': 'ইমেইল / পাসওয়ার্ড',
    'otp_tab': 'ফোন ওটিপি',
    'forgot_pw': 'পাসওয়ার্ড ভুলে গেছেন?',
    'send_otp': 'ওটিপি পাঠান',
    'verify_otp': 'যাচাই ও সাইন ইন',
    'book': 'বুক করুন',
    'active': 'চলমান',
    'rent': 'রেন্ট-এ-কার',
    'history': 'হিস্ট্রি',
    'account': 'অ্যাকাউন্ট',
    'home': 'হোম',
    'pool': 'পুল',
    'ride': 'রাইড',
    'earnings': 'আয়',
    'shared_pool': 'শেয়ার্ড পুল',
    'private_full': 'পুরো গাড়ি',
    'pickup': 'পিকআপ',
    'dropoff': 'গন্তব্য',
    'fair_fare': 'ন্যায্য ভাড়া',
    'your_offer': 'আপনার অফার (টাকা)',
    'post_request': 'রাইড রিকোয়েস্ট দিন',
    'accept': 'গ্রহণ করুন',
    'reject': 'বাতিল',
    'counter': 'কাউন্টার-বিড',
    'pickup_pin': 'পিকআপ পিন',
    'verify_pin': 'পিকআপ পিন যাচাই',
    'chat': 'চ্যাট',
    'call': 'কল করুন',
    'share_trip': 'লাইভ ট্রিপ শেয়ার',
    'sos': 'জরুরি SOS',
    'wallet': 'ওয়ালেট',
    'credit_limit': 'ক্যাশ কমিশন লিমিট',
    'verification_required': 'ড্রাইভার ভেরিফিকেশন প্রয়োজন',
    'biometric_lock': 'বায়োমেট্রিক লক',
    'language': 'ভাষা (বাংলা / EN)',
    'logout': 'লগ আউট',
    'women_only': 'শুধু নারী কো-রাইডার (ভেরিফায়েড ড্রাইভার)',
    'family_only': 'ফ্যামিলি-অনলি পুল',
    'any_pool': 'ওপেন শেয়ার্ড পুল',
    'offline_queue': 'অফলাইন জিপিএস কিউ',
    'live': 'লাইভ',
    'offline': 'অফলাইন',
  };
}
