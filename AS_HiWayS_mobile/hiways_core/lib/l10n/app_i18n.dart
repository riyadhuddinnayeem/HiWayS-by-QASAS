import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Instant bilingual English / বাংলা localization controller synced with `users.preferred_lang`.
class AppI18n extends ChangeNotifier {
  static const String _prefKey = 'hiways_preferred_lang';

  /// Initializes in-memory SharedPreferences for widget/unit tests.
  @visibleForTesting
  static void setMockInitialValues([Map<String, Object> values = const {}]) {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(values);
  }

  String _lang = 'en';

  String get lang => _lang;
  bool get isBn => _lang == 'bn';
  Locale get locale => Locale(_lang);

  Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      final saved = prefs.getString(_prefKey);
      if (saved == 'bn' || saved == 'en') {
        _lang = saved!;
        notifyListeners();
      }
    } catch (_) {
      // Non-fatal in headless test environments or stalled storage.
    }
  }

  Future<void> setLang(String next) async {
    final normalized = next == 'bn' ? 'bn' : 'en';
    if (_lang == normalized) return;
    _lang = normalized;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      await prefs.setString(_prefKey, normalized);
    } catch (_) {}
  }

  Future<void> toggle() => setLang(isBn ? 'en' : 'bn');

  void syncFromUser(String? preferredLang) {
    if (preferredLang == 'bn' || preferredLang == 'en') {
      if (_lang != preferredLang) {
        _lang = preferredLang!;
        notifyListeners();
      }
    }
  }

  /// Looks up a translation key with optional `{placeholder}` interpolation.
  String t(String key, [Map<String, Object?> params = const {}]) {
    final entry = _strings[key];
    var text = entry == null ? key : (isBn ? entry.$2 : entry.$1);
    if (params.isNotEmpty) {
      params.forEach((k, v) {
        text = text.replaceAll('{$k}', '${v ?? ''}');
      });
    }
    return text;
  }

  String statusLabel(String status) {
    return t('status.$status');
  }

  String vehicleLabel(String category) {
    return t('vehicle.$category');
  }

  static const Map<String, (String, String)> _strings = {
    // Brand & Auth
    'brand.name': ('HiWayS by QASAS', 'হাইওয়েজ বাই কাসাস'),
    'brand.riderTagline': (
      'Bangladesh intercity carpool, private hire & Rent-a-Car',
      'বাংলাদেশ আন্তঃজেলা কারপুল, প্রাইভেট গাড়ি ও রেন্ট-এ-কার'
    ),
    'brand.driverTagline': (
      'Verified intercity drivers — higher earnings, zero empty returns',
      'ভেরিফাইড আন্তঃজেলা ড্রাইভার — বেশি আয়, শূন্য খালি ফেরা'
    ),
    'auth.signIn': ('Sign in', 'সাইন ইন'),
    'auth.signUp': ('Create account', 'অ্যাকাউন্ট তৈরি করুন'),
    'auth.phoneOtp': ('Phone OTP', 'ফোন ওটিপি'),
    'auth.emailPass': ('Email / Username', 'ইমেইল / ইউজারনেম'),
    'auth.forgotPassword': ('Forgot password?', 'পাসওয়ার্ড ভুলে গেছেন?'),
    'auth.resetPassword': ('Reset password', 'পাসওয়ার্ড রিসেট করুন'),
    'auth.sendOtp': ('Send OTP', 'ওটিপি পাঠান'),
    'auth.verifyOtp': ('Verify & continue', 'যাচাই করে এগিয়ে যান'),
    'auth.phoneHint': ('01XXXXXXXXX', '০১XXXXXXXXX'),
    'auth.otpHint': ('6-digit code', '৬ সংখ্যার কোড'),
    'auth.identifier': ('Email or username', 'ইমেইল বা ইউজারনেম'),
    'auth.password': ('Password', 'পাসওয়ার্ড'),
    'auth.newPassword': ('New password', 'নতুন পাসওয়ার্ড'),
    'auth.fullName': ('Full name', 'পূর্ণ নাম'),
    'auth.username': ('Username', 'ইউজারনেম'),
    'auth.email': ('Email', 'ইমেইল'),
    'auth.signOut': ('Sign out', 'সাইন আউট'),
    'auth.wrongRoleRider': (
      'This account is Driver-only. Please sign in with HiWayS Driver.',
      'এই অ্যাকাউন্টটি শুধুমাত্র ড্রাইভারের জন্য। HiWayS Driver অ্যাপে লগইন করুন।'
    ),
    'auth.wrongRoleDriver': (
      'This account is Passenger-only. Please sign in with HiWayS Rider.',
      'এই অ্যাকাউন্টটি শুধুমাত্র যাত্রীর জন্য। HiWayS Rider অ্যাপে লগইন করুন।'
    ),
    'auth.biometricUnlock': ('Unlock with Biometrics', 'বায়োমেট্রিক দিয়ে আনলক করুন'),
    'auth.biometricPrompt': (
      'Verify your identity to unlock HiWayS',
      'HiWayS আনলক করতে পরিচয় যাচাই করুন'
    ),

    // Tabs
    'tab.book': ('Book', 'বুক'),
    'tab.active': ('Active', 'সক্রিয়'),
    'tab.rentals': ('Rentals', 'রেন্টাল'),
    'tab.history': ('History', 'ইতিহাস'),
    'tab.account': ('Account', 'অ্যাকাউন্ট'),
    'tab.home': ('Home', 'হোম'),
    'tab.pool': ('Pool', 'পুল'),
    'tab.activeRide': ('Active Ride', 'চলমান ট্রিপ'),
    'tab.earnings': ('Earnings', 'আয়'),

    // Trip modes & comfort
    'mode.shared': ('Shared Pool', 'শেয়ার্ড পুল'),
    'mode.private_full': ('Full-Car Private', 'সম্পূর্ণ প্রাইভেট'),
    'mode.rental': ('Rent-a-Car', 'রেন্ট-এ-কার'),
    'comfort.seats': ('Seats', 'আসন'),
    'comfort.luggage': ('Luggage', 'লাগেজ'),
    'comfort.ac': ('AC preferred', 'এসি পছন্দনীয়'),
    'comfort.poolPref': ('Co-rider preference', 'সহযাত্রী পছন্দ'),
    'comfort.any': ('Any', 'যেকোনো'),
    'comfort.women_only': ('Women only', 'শুধু নারী'),
    'comfort.family_only': ('Family only', 'শুধু পরিবার'),
    'comfort.payment': ('Payment', 'পেমেন্ট'),
    'comfort.cash': ('Cash', 'নগদ'),
    'comfort.online': ('Online (bKash / SSL)', 'অনলাইন (বিকাশ / SSL)'),
    'comfort.asap': ('ASAP (Now)', 'এখনই (ASAP)'),
    'comfort.scheduled': ('Scheduled (BST)', 'নির্ধারিত সময়'),

    // Vehicle classes
    'vehicle.sedan': ('Sedan', 'সেডান'),
    'vehicle.mpv': ('Executive MPV', 'এক্সিকিউটিভ এমপিভি'),
    'vehicle.microbus': ('Standard Microbus', 'মাইক্রোবাস'),
    'vehicle.grand_cabin': ('Grand Cabin', 'গ্র্যান্ড কেবিন'),
    'vehicle.suv': ('Luxury SUV', 'লাক্সারি এসইউভি'),
    'vehicle.coaster': ('Tourist Minibus', 'ট্যুরিস্ট মিনিবাস'),

    // Booking & Pricing
    'book.pickup': ('Pickup point', 'পিকআপ স্থান'),
    'book.dropoff': ('Drop-off destination', 'গন্তব্য স্থান'),
    'book.selectLocation': ('Tap to choose location', 'স্থান নির্বাচন করতে ট্যাপ করুন'),
    'book.yourOffer': ('Your offer (BDT)', 'আপনার প্রস্তাবিত ভাড়া (৳)'),
    'book.postRequest': ('Post Ride Request', 'ট্রিপ রিকোয়েস্ট পোস্ট করুন'),
    'book.maxSoloBid': ('Max Guaranteed Solo Bid', 'সর্বোচ্চ নিশ্চিত একক ভাড়া'),
    'book.estShared': ('Est. Shared Fare', 'আনুমানিক শেয়ার্ড ভাড়া'),
    'book.factorBreakdown': ('7-Factor Pricing Breakdown', '৭-ফ্যাক্টর ভাড়া বিশ্লেষণ'),
    'book.surgeCap': ('Surge cap active', 'সার্জ লিমিট সক্রিয়'),
    'book.quorumPool': ('Per-Seat Quorum Pool (≥60% seats)', 'প্রতি আসন কোরাম পুল (≥৬০% আসন)'),
    'book.bidGuardrail': (
      'Offer must be between {min} and {max} in ৳5 steps',
      'প্রস্তাবিত ভাড়া {min} থেকে {max} এর মধ্যে ৳৫ গুণিতকে হতে হবে'
    ),

    // Location picker
    'picker.title': ('Select Bangladesh Location', 'বাংলাদেশের স্থান নির্বাচন করুন'),
    'picker.search': ('Search town, area, landmark...', 'শহর, এলাকা বা ল্যান্ডমার্ক খুঁজুন...'),
    'picker.tabHubs': ('Hubs', 'হাব'),
    'picker.tabBrowse': ('Districts', 'জেলা'),
    'picker.tabSaved': ('Saved', 'সংরক্ষিত'),
    'picker.tabMap': ('Map Pin', 'ম্যাপ পিন'),
    'picker.useGps': ('Use my GPS', 'আমার জিপিএস ব্যবহার করুন'),
    'picker.confirmPin': ('Confirm this pin', 'এই পিন নিশ্চিত করুন'),
    'picker.outsideBd': (
      'Please choose a point inside Bangladesh',
      'অনুগ্রহ করে বাংলাদেশের ভেতরের একটি স্থান নির্বাচন করুন'
    ),

    // Active ride, Bidding & Safety
    'active.pickupPin': ('Pickup PIN', 'পিকআপ পিন'),
    'active.pinHint': (
      'Show this 4-digit PIN only to your driver at boarding',
      'গাড়িতে ওঠার সময় শুধু ড্রাইভারকে এই ৪ সংখ্যার পিন দেখান'
    ),
    'active.shareTrip': ('Share Live Trip', 'লাইভ ট্রিপ শেয়ার করুন'),
    'active.chat': ('Chat', 'চ্যাট'),
    'active.call': ('Call', 'কল'),
    'active.sos': ('SOS', 'জরুরি SOS'),
    'active.coRiders': ('Verified Co-Riders', 'সহযাত্রী তথ্য'),
    'active.incomingBids': ('Incoming Counter-Bids', 'ড্রাইভারের পাল্টা প্রস্তাব'),
    'active.acceptBid': ('Accept', 'গ্রহণ করুন'),
    'active.rejectBid': ('Decline', 'প্রত্যাখ্যান'),
    'active.cancelTrip': ('Cancel', 'বাতিল'),
    'active.graceNote': (
      'Free cancel within 5 min of confirmation or >2h before pickup',
      'নিশ্চিতের ৫ মিনিটের মধ্যে অথবা পিকআপের ২ ঘণ্টার আগে ফ্রি বাতিল'
    ),
    'active.cooldownBanner': (
      'Cooldown active until {until} due to 3 consecutive late cancels.',
      'পরপর ৩ বার দেরিতে বাতিল করায় {until} পর্যন্ত কুলডাউন সক্রিয়।'
    ),

    // Chat & Quick Replies
    'chat.title': ('Trip Chat', 'ট্রিপ চ্যাট'),
    'chat.hint': ('Type a message...', 'বার্তা লিখুন...'),
    'chat.qr1': ("I'm at the pickup point", 'আমি পিকআপ পয়েন্টে আছি'),
    'chat.qr2': ('5 mins away', '৫ মিনিটের মধ্যে পৌঁছাচ্ছি'),
    'chat.qr3': ('Waiting near toll plaza', 'টোল প্লাজার কাছে অপেক্ষা করছি'),

    // SOS
    'sos.title': ('Emergency SOS Alert', 'জরুরি SOS সতর্কতা'),
    'sos.body': (
      'Alerts HiWayS Command Center immediately with your live GPS coordinates.',
      'আপনার লাইভ জিপিএস অবস্থানসহ তাৎক্ষণিকভাবে HiWayS কমান্ড সেন্টারে সতর্কতা পাঠাবে।'
    ),
    'sos.noteHint': ('Optional details (landmark, vehicle issue...)', 'ঐচ্ছিক বিবরণ (ল্যান্ডমার্ক, সমস্যা...)'),
    'sos.sendAlert': ('Send SOS Alert Now', 'এখনই SOS পাঠান'),
    'sos.call999': ('Call 999 Emergency', '৯৯৯ জরুরি সেবা কল করুন'),
    'sos.sent': ('SOS alert dispatched to HiWayS Operations', 'HiWayS অপারেশনসে SOS পাঠানো হয়েছে'),

    // Driver specific
    'driver.verifyRequired': ('Verification Required', 'ভেরিফিকেশন প্রয়োজন'),
    'driver.verifyBanner': (
      'Upload NID, Driving Licence & Vehicle Registration to unlock bidding & rentals.',
      'বিড ও রেন্টাল চালু করতে এনআইডি, ড্রাইভিং লাইসেন্স ও গাড়ির কাগজ জমা দিন।'
    ),
    'driver.verifyCta': ('Complete KYC', 'ভেরিফিকেশন সম্পন্ন করুন'),
    'driver.creditLimitTitle': ('Commission Settlement Required', 'কমিশন পরিশোধ প্রয়োজন'),
    'driver.creditLimitBody': (
      'Wallet balance is below -৳1,500. Top up online to resume bidding & rental claims.',
      'ওয়ালেট ব্যালেন্স -৳১,৫০০ এর নিচে। বিডিং ও রেন্টাল চালু করতে অনলাইনে টপ-আপ করুন।'
    ),
    'driver.acceptOffer': ('Accept Offer', 'অফার গ্রহণ করুন'),
    'driver.counterBid': ('Counter-Bid', 'পাল্টা প্রস্তাব'),
    'driver.startRide': ('Start Highway Ride', 'হাইওয়ে ট্রিপ শুরু করুন'),
    'driver.enterPin': ('Verify Pickup PIN', 'পিকআপ পিন যাচাই করুন'),
    'driver.dropoff': ('Complete Drop-off', 'ড্রপ-অফ সম্পন্ন করুন'),
    'driver.completeRide': ('Complete Ride', 'ট্রিপ শেষ করুন'),
    'driver.noShow': ('Mark No-Show', 'অনুপস্থিত (No-Show)'),
    'driver.corridors': ('Saved Highway Corridors', 'সংরক্ষিত হাইওয়ে করিডোর'),
    'driver.vehicle': ('Vehicle Profile', 'গাড়ির তথ্য'),
    'driver.claimRental': ('Claim Rental', 'রেন্টাল ক্লেইম করুন'),
    'driver.offlineQueue': (
      '{count} GPS pings queued offline — auto-flushing on reconnect',
      '{count}টি জিপিএস পিং অফলাইনে সংরক্ষিত — নেটওয়ার্ক ফিরলেই পাঠানো হবে'
    ),

    // Rentals & Wallets & Receipts
    'rental.quote': ('Upfront Fixed Quote', 'নির্ধারিত ফিক্সড ভাড়া'),
    'rental.book': ('Confirm Rent-a-Car', 'রেন্ট-এ-কার নিশ্চিত করুন'),
    'rental.days': ('Days', 'দিন'),
    'rental.fuelIncluded': ('Include fuel (200 km/day)', 'জ্বালানি অন্তর্ভুক্ত (২০০ কিমি/দিন)'),
    'rental.terms': (
      'Body Rent + Driver Included · 10h / 200 km per day',
      'গাড়ি ভাড়া + ড্রাইভার অন্তর্ভুক্ত · প্রতিদিন ১০ ঘণ্টা / ২০০ কিমি'
    ),
    'wallet.riderTitle': ('HiWayS Rider Wallet', 'হাইওয়েজ রাইডার ওয়ালেট'),
    'wallet.driverTitle': ('Driver Wallet & Ledger', 'ড্রাইভার ওয়ালেট ও খতিয়ান'),
    'wallet.topup': ('Online Top-Up', 'অনলাইন টপ-আপ'),
    'wallet.payout': ('Request Payout', 'টাকা উত্তোলন'),
    'wallet.withdraw': ('Withdraw Savings', 'সঞ্চয় উত্তোলন'),
    'receipt.title': ('Digital Fare Receipt', 'ডিজিটাল ভাড়া রসিদ'),
    'receipt.capGuarantee': (
      'Passenger Cap Guarantee: Never more than contracted bid for A→B.',
      'যাত্রী সুরক্ষা গ্যারান্টি: চুক্তিবদ্ধ ভাড়ার চেয়ে কখনোই বেশি নয়।'
    ),
    'receipt.detourGuarantee': (
      'Detour Immunity: ৳0 added for co-rider pickups/drop-offs.',
      'ডিট্যুর সুরক্ষা: সহযাত্রীর পিকআপ/ড্রপ-অফে ৳০ অতিরিক্ত চার্জ।'
    ),
    'receipt.savingsCredited': (
      'Shared savings credited to Rider Wallet',
      'শেয়ার্ড সঞ্চয় রাইডার ওয়ালেটে জমা হয়েছে'
    ),

    // Common & States
    'common.retry': ('Retry', 'আবার চেষ্টা করুন'),
    'common.refresh': ('Refresh', 'রিফ্রেশ'),
    'common.save': ('Save', 'সংরক্ষণ'),
    'common.submit': ('Submit', 'জমা দিন'),
    'common.close': ('Close', 'বন্ধ করুন'),
    'common.offline': (
      'Highway dead zone detected — showing cached view',
      'নেটওয়ার্ক সংযোগ বিচ্ছিন্ন — সংরক্ষিত তথ্য দেখানো হচ্ছে'
    ),
    'common.language': ('Language', 'ভাষা'),
    'common.savedPlaces': ('Saved Places', 'সংরক্ষিত স্থান'),
    'common.notifications': ('Notifications', 'নোটিফিকেশন'),
    'common.disputes': ('Trip Disputes', 'ট্রিপ অভিযোগ'),
    'common.ratings': ('Ratings & Reviews', 'রেটিং ও রিভিউ'),
    'common.rateTrip': ('Rate Trip', 'ট্রিপ রেট করুন'),
    'common.reportDispute': ('Report Issue', 'সমস্যা জানান'),

    // Status labels
    'status.open': ('Open', 'খোলা'),
    'status.matched': ('Matched', 'ম্যাচ হয়েছে'),
    'status.waiting': ('Waiting', 'অপেক্ষমান'),
    'status.confirmed': ('Confirmed', 'নিশ্চিত'),
    'status.onboard': ('Onboard', 'গাড়িতে আছেন'),
    'status.in_progress': ('In Progress', 'চলমান'),
    'status.active': ('Active', 'সক্রিয়'),
    'status.assigned': ('Assigned', 'ড্রাইভার নির্ধারিত'),
    'status.pending': ('Pending', 'অপেক্ষমান'),
    'status.approved': ('Approved', 'অনুমোদিত'),
    'status.rejected': ('Rejected', 'প্রত্যাখ্যাত'),
    'status.completed': ('Completed', 'সম্পন্ন'),
    'status.cancelled': ('Cancelled', 'বাতিল'),
    'status.expired': ('Expired', 'মেয়াদোত্তীর্ণ'),
  };
}
