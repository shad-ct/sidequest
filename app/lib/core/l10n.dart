/// Minimal, dependency-free UI strings (English + Malayalam). Content strings live in assets/content.
/// To add a language: add a column to every entry and to `supportedLocales` in app.dart.
class S {
  const S(this.lang);
  final String lang;

  String t(String key) => _t[key]?[lang] ?? _t[key]?['en'] ?? key;

  static const Map<String, Map<String, String>> _t = {
    'nav_home': {'en': 'Home', 'ml': 'ഹോം'},
    'nav_explore': {'en': 'Explore', 'ml': 'പര്യവേക്ഷണം'},
    'nav_quests': {'en': 'Quests', 'ml': 'ദൗത്യങ്ങൾ'},
    'nav_collection': {'en': 'Collection', 'ml': 'ശേഖരം'},
    'nav_profile': {'en': 'Profile', 'ml': 'പ്രൊഫൈൽ'},
    'tagline': {'en': 'Collect experiences. Not followers.', 'ml': 'അനുഭവങ്ങൾ ശേഖരിക്കൂ. ഫോളോവേഴ്സിനെയല്ല.'},
    'daily_adventure': {'en': 'Your daily adventure', 'ml': 'ഇന്നത്തെ സാഹസം'},
    'quick_actions': {'en': 'Quick actions', 'ml': 'പെട്ടെന്നുള്ള പ്രവൃത്തികൾ'},
    'start_adventure': {'en': 'Start an adventure', 'ml': 'സാഹസം തുടങ്ങൂ'},
    'conversation_starter': {'en': 'Conversation starter', 'ml': 'സംഭാഷണം തുടങ്ങാൻ'},
    'explore_nearby': {'en': 'Explore nearby', 'ml': 'സമീപം കാണൂ'},
    'continue_missions': {'en': 'Continue missions', 'ml': 'ദൗത്യങ്ങൾ തുടരൂ'},
    'offline_mode': {'en': 'Offline mode', 'ml': 'ഓഫ്‌ലൈൻ മോഡ്'},
    'start_mission': {'en': 'Start mission', 'ml': 'ദൗത്യം തുടങ്ങൂ'},
    'save_later': {'en': 'Save for later', 'ml': 'പിന്നീടേക്ക്'},
    'skip': {'en': 'Skip', 'ml': 'ഒഴിവാക്കൂ'},
    'mark_completed': {'en': 'Mark completed', 'ml': 'പൂർത്തിയായി'},
    'safety_reminder': {
      'en': "Respect boundaries. If someone isn't interested, thank them and move on.",
      'ml': 'അതിരുകൾ മാനിക്കൂ. ആർക്കെങ്കിലും താൽപ്പര്യമില്ലെങ്കിൽ, നന്ദി പറഞ്ഞ് മുന്നോട്ട് പോകൂ.'
    },
    'offline_banner': {'en': 'Offline: your missions, prompts and journal still work.', 'ml': 'ഓഫ്‌ലൈൻ: ദൗത്യങ്ങളും ചോദ്യങ്ങളും ജേണലും ഇപ്പോഴും ലഭ്യമാണ്.'},
    'level': {'en': 'Level', 'ml': 'ലെവൽ'},
    'streak': {'en': 'day streak', 'ml': 'ദിവസ തുടർച്ച'},
    'experiences': {'en': 'Experiences', 'ml': 'അനുഭവങ്ങൾ'},
    'achievements': {'en': 'Achievements', 'ml': 'നേട്ടങ്ങൾ'},
    'journal': {'en': 'Journal', 'ml': 'ജേണൽ'},
    'another_question': {'en': 'Another question', 'ml': 'മറ്റൊരു ചോദ്യം'},
    'rescue_me': {'en': 'Conversation rescue', 'ml': 'സംഭാഷണ സഹായം'},
    'discoverable': {'en': 'Discoverable to nearby adventurers', 'ml': 'സമീപമുള്ള സാഹസികർക്ക് കാണാം'},
    'go_invisible': {'en': 'Go invisible', 'ml': 'അദൃശ്യമാകൂ'},
    'no_nearby': {
      'en': "No adventurers nearby right now. That's normal! Try a hotspot or an offline mission.",
      'ml': 'ഇപ്പോൾ സമീപത്ത് സാഹസികർ ഇല്ല. അത് സാധാരണമാണ്! ഒരു ഹോട്ട്‌സ്പോട്ടോ ഓഫ്‌ലൈൻ ദൗത്യമോ പരീക്ഷിക്കൂ.'
    },
    'welcome_back': {'en': 'Welcome back, adventurer', 'ml': 'തിരികെ സ്വാഗതം, സാഹസികാ'},
    'comfort_journey': {'en': 'Social comfort journey', 'ml': 'സാമൂഹിക ആത്മവിശ്വാസ യാത്ര'},
    'stage_1': {'en': 'Greeting people', 'ml': 'ആളുകളെ അഭിവാദ്യം ചെയ്യൽ'},
    'stage_2': {'en': 'Asking simple questions', 'ml': 'ലളിതമായ ചോദ്യങ്ങൾ'},
    'stage_3': {'en': 'Short conversations', 'ml': 'ചെറിയ സംഭാഷണങ്ങൾ'},
    'stage_4': {'en': 'Discovering shared interests', 'ml': 'പൊതു താൽപ്പര്യങ്ങൾ'},
    'stage_5': {'en': 'Group activities', 'ml': 'ഗ്രൂപ്പ് പ്രവർത്തനങ്ങൾ'},
    'stage_6': {'en': 'Lasting connections', 'ml': 'നിലനിൽക്കുന്ന ബന്ധങ്ങൾ'},
    'stories_wall': {'en': 'Stories wall', 'ml': 'കഥകളുടെ ചുമർ'},
    'adventures': {'en': 'Group adventures', 'ml': 'ഗ്രൂപ്പ് സാഹസങ്ങൾ'},
    'friends': {'en': 'Friends', 'ml': 'സുഹൃത്തുക്കൾ'},
    'privacy': {'en': 'Privacy & safety', 'ml': 'സ്വകാര്യതയും സുരക്ഷയും'},
    'mission_packs': {'en': 'Mission packs', 'ml': 'ദൗത്യ പാക്കുകൾ'},
    'sign_in': {'en': 'Sign in or register', 'ml': 'സൈൻ ഇൻ / രജിസ്റ്റർ'},
    'account_needed': {'en': 'Create a free account to use social features.', 'ml': 'സോഷ്യൽ ഫീച്ചറുകൾക്ക് ഒരു സൗജന്യ അക്കൗണ്ട് വേണം.'},
  };
}
