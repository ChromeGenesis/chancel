import 'dart:convert';
import 'package:sqlite3/sqlite3.dart';

import '../../models/models.dart';
import '../logger.dart';

/// Seeds default templates, service order plans, cue presets, and custom songs into SQLite.
class DatabaseSeeder {
  DatabaseSeeder._();

  /// Runs complete database seeding within a single transaction.
  static void seedAll(Database db) {
    db.execute('BEGIN TRANSACTION;');
    try {
      seedCuePresets(db);
      seedDefaultServicePlans(db);
      seedCustomSongs(db);
      db.execute('COMMIT;');
      Logger.info('DatabaseSeeder: Successfully seeded default SQLite templates, plans, and songs.');
    } catch (e) {
      db.execute('ROLLBACK;');
      Logger.error('DatabaseSeeder: Failed to seed database: $e');
      rethrow;
    }
  }

  /// Seeds standard custom songs (e.g. Eze Abata by Chinyere Udoma).
  static void seedCustomSongs(Database db) {
    final stmt = db.prepare('''
      INSERT OR REPLACE INTO custom_songs (id, title, artist, musical_key, ccli, category, sections_json, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
    ''');

    final now = DateTime.now().millisecondsSinceEpoch;
    for (final song in defaultCustomSongs) {
      stmt.execute([
        song.id,
        song.title,
        song.artist,
        song.key,
        song.ccli,
        song.category,
        json.encode(song.sections.map((s) => s.toJson()).toList()),
        now,
        now,
      ]);
    }
    stmt.close();
  }

  /// Seeds standard presets for Stage Cues, Countdowns, Church Branding, and Alerts.
  static void seedCuePresets(Database db) {
    final stmt = db.prepare('''
      INSERT OR REPLACE INTO cue_presets (id, type, title, subtitle, duration_minutes, icon_name, payload_json, sort_order)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?);
    ''');

    for (int i = 0; i < defaultStageCuePresets.length; i++) {
      final p = defaultStageCuePresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    for (int i = 0; i < defaultCountdownPresets.length; i++) {
      final p = defaultCountdownPresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    for (int i = 0; i < defaultLogoPresets.length; i++) {
      final p = defaultLogoPresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    for (int i = 0; i < defaultAlertPresets.length; i++) {
      final p = defaultAlertPresets[i];
      stmt.execute([
        p.id,
        p.type.name,
        p.title,
        p.subtitle,
        p.durationMinutes,
        p.iconName,
        json.encode(p.payload),
        i,
      ]);
    }

    stmt.close();
  }

  /// Seeds default Sunday Morning, Midweek Communion, and Youth Encounter plans.
  static void seedDefaultServicePlans(Database db) {
    final planStmt = db.prepare('''
      INSERT OR REPLACE INTO service_plans (id, title, theme, leader, date, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?);
    ''');

    final cueStmt = db.prepare('''
      INSERT OR REPLACE INTO service_cues (id, plan_id, type, title, subtitle, duration_minutes, notes, is_completed, payload_json, sort_order)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
    ''');

    for (final plan in buildDefaultServicePlans()) {
      planStmt.execute([
        plan.id,
        plan.title,
        plan.theme,
        plan.leader,
        plan.date,
        plan.createdAtEpochMs,
        plan.updatedAtEpochMs,
      ]);

      for (int i = 0; i < plan.items.length; i++) {
        final cue = plan.items[i];
        cueStmt.execute([
          cue.id,
          plan.id,
          cue.type.name,
          cue.title,
          cue.subtitle,
          cue.durationMinutes,
          cue.notes,
          cue.isCompleted ? 1 : 0,
          json.encode(cue.payload),
          i,
        ]);
      }
    }

    planStmt.close();
    cueStmt.close();
  }

  // ── Seed Data Definitions ──────────────────────────────────────────────────

  static final List<SongItem> defaultCustomSongs = [
    SongItem(
      id: 'song-custom-eze-abata',
      title: 'Eze Abata (The King is Here)',
      artist: 'Chinyere Udoma',
      key: 'C',
      category: 'Praise & Worship',
      sections: [
        const SongSection(
          name: 'Refrain',
          lines: [
            'Obata obie okwu m (When God arrives, prayers are answered)',
            'Obata obu wa agha (When God arrives, He fights my battles)',
            'Obatara be nwanyi aga anu akwa nwa (When God arrives, the barren conceives)',
            'Obata ihe adi mma (When he comes, He fixes it all)',
            'Oke chi na eme mma e (Great God that does great things)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Verse 1',
          lines: [
            'Ah eh, eze abata eh (Eh, the King is here!)',
            'Ah eh, eze abata eh (Eh, the King is here!)',
            'Eze Abata (The King is here)',
            'Eze anawara ilo, epkupurum gi okpu, o (I make way and bow to You, my King)',
            'Oji mmiri enye nwa nafo dike na dimkpa na Agha (He that forms a child from fluid, Mighty Warrior)',
            'Oke mmuo, oke chi (Great Eternal Spirit, Great God)',
            'Ozowara enyi zogbuo agu (He that kills and makes alive)',
            'Otigburu dibia na iru alusi ya (He that humiliates other gods and their worshipers)',
            'Oke chi na eri oke aja bilie (The Great and Mighty King is here)',
            'Oghuru mmanya jide onweya aka na eze m abata (let the scoffers be shown in the presence of the King)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Chorus',
          lines: [
            'Okwa akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Refrain 2',
          lines: [
            'Obata obie okwu m (When God arrives, prayers are answered)',
            'Obata obu wa agha (When God arrives, He fights my battles)',
            'Obatara be nwanyi aga anu akwa nwa (When God arrives, the barren conceives)',
            'Obata ihe adi mma (When he comes, He fixes it all)',
            'Oke chi na eme mma e (Great God that does great things)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Verse 2',
          lines: [
            'Ah eh, eze abata eh (Eh, the King is here!)',
            'Ah eh, eze abata eh (Eh, the King is here!)',
            'Obatara na ndum ihe ebube eme (He came to my life and wonders happened)',
            'Okechi abata ogbor (When the Great King comes in)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
            'Obatara na ndum ihe ebube eme (He came to my life and wonders happened)',
            'Okechi abata ogbor (When the Great King comes in)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Verse 3',
          lines: [
            'Obata ebe enwere nsogbu ezigbo udo ga adigodu (He comes and bring peace in times of trouble)',
            'Obata ezinulo nwanne amara nwanne ya (When He is invited into families, love flows)',
            'Di na nwunye mee ya di, Love aburu nwatiti (When he comes into marriages, love overflows)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Verse 4',
          lines: [
            'Ozute onye nor na oria oria ahu ala (Kpam! Kpam! Kpam!) (When the sick encounter Him, healing overflows)',
            'Obata ezinulo nwanne amara nwanne ya o (When He is invited into families, love flows)',
            'Di na nwunye mee ya di, Love aburu nwatiti (When he comes into marriages, love overflows)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Verse 5',
          lines: [
            'Atuoro amara ya amara nu o (If you know, you know)',
            'Atuoro ofeke ofenye isi na ohia (If you don’t know, you don’t know)',
            'Ndi na amaghi Jesus amaghi kwanu uto ndu o (Those who don’t know Jesus, know no peace)',
            'Onweghi Jesus, onweghi kwanu enjoyment (Without Jesus there is no enjoyment)',
            'Gi onye juru Jesus ebere gi na eme m (I feel sorry for you who rejects Jesus)',
            'In fact, ebere gi na eme m (I feel very sorry for you)',
            'Ebere gi na emesi mu ike (I deeply, feel sorry for you)',
          ],
        ),
        const SongSection(
          name: 'Verse 6',
          lines: [
            'Eze abata o! (The King is here!)',
            'Oke mmuo bata ogbor ya edozie onodu m (When the Great and Everlasting Spirit enters, He fixes everything)',
            'Odogwu ‘bata ogbor ya eburu mka mu a (When my warrior comes in, my problems disappear)',
            'Okechi abata ogbor (When the Great King comes in)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Verse 7',
          lines: [
            'Tuo nu ya utu gbara igwe (All hail the expert of the impossible)',
            'Utu gbar’igwe, oke akum bgawara ugbor (Hail to the expert of impossible, King of the Leviathans)',
            'Mmiri riri enyi (The great storm that is larger than life)',
            'Chi Ebube nnor (Welcome, King of Glory)',
            'Ogada gidigidi gidigidi gi ka anyi gi aba mba (For your sake we boast, King of the Universe)',
            'Okechi abata ogbor (When the Great King comes in)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Verse 8',
          lines: [
            'Utu gbar’igwe, oke akum bgawara ugbor (Hail to the expert of impossible, King of the Leviathans)',
            'Mmiri riri enyi (The great storm that is larger than life)',
            'Chi Ebube nnor (Welcome, King of Glory)',
            'Ogada gidigidi gidigidi gi ka anyi gi aba mba (For your sake we boast, King of the Universe)',
            'Okechi abata ogbor (When the Great King comes in)',
            'Akpolie Chukwu ebube, ihe ebube eme (When we call on God, wonders happen)',
          ],
        ),
        const SongSection(
          name: 'Outro',
          lines: [
            'Okwa agbanwe dike izu, agba ya mgba abuo (If you make a decision without Him, you’ll repeat the process)',
            'Oke mmonwu bata ogbor ya eme ka osi eme oh (The King with an unusual attitude)',
            'Eze ana awara ilo, olum ekene ah eh (Make way and bow to the King)',
          ],
        ),
      ],
    ),
  ];

  static const List<PresetTemplateItem> defaultStageCuePresets = [
    PresetTemplateItem(
      id: 'stage_welcome',
      type: ServiceCueType.header,
      title: 'Welcome & Pastoral Greetings',
      subtitle: 'Guest Reception & Announcements',
      durationMinutes: 5,
      iconName: 'waving_hand_outlined',
    ),
    PresetTemplateItem(
      id: 'stage_opening_prayer',
      type: ServiceCueType.header,
      title: 'Opening Prayer & Invocation',
      subtitle: 'Service Dedication & Thanksgiving',
      durationMinutes: 5,
      iconName: 'volunteer_activism_outlined',
    ),
    PresetTemplateItem(
      id: 'stage_praise_worship',
      type: ServiceCueType.header,
      title: 'Praise & Worship Session',
      subtitle: 'Worship Team & Choir Ministrations',
      durationMinutes: 20,
      iconName: 'music_note_rounded',
    ),
    PresetTemplateItem(
      id: 'stage_scripture_reading',
      type: ServiceCueType.header,
      title: 'Congregational Scripture Reading',
      subtitle: 'Passage Declaration & Reading',
      durationMinutes: 5,
      iconName: 'menu_book_outlined',
    ),
    PresetTemplateItem(
      id: 'stage_announcements',
      type: ServiceCueType.header,
      title: 'Announcements & Upcoming Events',
      subtitle: 'Church Secretary / Video Notices',
      durationMinutes: 5,
      iconName: 'campaign_outlined',
    ),
    PresetTemplateItem(
      id: 'stage_sermon',
      type: ServiceCueType.header,
      title: 'Sermon / Main Message',
      subtitle: 'Pastor / Guest Minister',
      durationMinutes: 40,
      iconName: 'mic_external_on_outlined',
    ),
    PresetTemplateItem(
      id: 'stage_tithes_offering',
      type: ServiceCueType.header,
      title: 'Tithes, Offering & Ministrations',
      subtitle: 'Giving & Financial Blessing',
      durationMinutes: 8,
      iconName: 'payments_outlined',
    ),
    PresetTemplateItem(
      id: 'stage_altar_call',
      type: ServiceCueType.header,
      title: 'Altar Call & Healing Ministry',
      subtitle: 'Salvation & Personal Ministry',
      durationMinutes: 10,
      iconName: 'favorite_border_rounded',
    ),
    PresetTemplateItem(
      id: 'stage_holy_communion',
      type: ServiceCueType.header,
      title: 'Holy Communion Session',
      subtitle: 'The Lord\'s Supper & Fellowship',
      durationMinutes: 15,
      iconName: 'wine_bar_outlined',
    ),
    PresetTemplateItem(
      id: 'stage_benediction',
      type: ServiceCueType.header,
      title: 'Benediction & Closing Blessing',
      subtitle: 'Pastoral Blessing & Dismissal',
      durationMinutes: 3,
      iconName: 'star_border_rounded',
    ),
  ];

  static const List<PresetTemplateItem> defaultCountdownPresets = [
    PresetTemplateItem(
      id: 'countdown_3m',
      type: ServiceCueType.countdown,
      title: 'Pre-Service Countdown (3m)',
      subtitle: 'Service Starting In 3 Minutes',
      durationMinutes: 3,
      payload: {'countdownSeconds': 180},
    ),
    PresetTemplateItem(
      id: 'countdown_5m',
      type: ServiceCueType.countdown,
      title: 'Pre-Service Countdown (5m)',
      subtitle: 'Welcome to Sanctuary',
      durationMinutes: 5,
      payload: {'countdownSeconds': 300},
    ),
    PresetTemplateItem(
      id: 'countdown_10m',
      type: ServiceCueType.countdown,
      title: 'Pre-Service Countdown (10m)',
      subtitle: 'Preparing For Celebration Service',
      durationMinutes: 10,
      payload: {'countdownSeconds': 600},
    ),
    PresetTemplateItem(
      id: 'countdown_15m',
      type: ServiceCueType.countdown,
      title: 'Pre-Service Countdown (15m)',
      subtitle: 'Fellowship & Gathering Time',
      durationMinutes: 15,
      payload: {'countdownSeconds': 900},
    ),
  ];

  static const List<PresetTemplateItem> defaultLogoPresets = [
    PresetTemplateItem(
      id: 'emblem',
      type: ServiceCueType.logo,
      title: 'Sanctuary Church Emblem',
      subtitle: 'Main church logo & sanctuary branding template',
      durationMinutes: 5,
      iconName: 'church_outlined',
      payload: {'logoTemplateId': 'emblem'},
    ),
    PresetTemplateItem(
      id: 'giving_first_bank',
      type: ServiceCueType.logo,
      title: 'First Bank Giving Template',
      subtitle: 'Church bank accounts for tithes & offerings',
      durationMinutes: 5,
      iconName: 'account_balance_outlined',
      payload: {'logoTemplateId': 'giving_first_bank'},
    ),
    PresetTemplateItem(
      id: 'theme_banner',
      type: ServiceCueType.logo,
      title: 'Annual Faith Theme Banner',
      subtitle: 'Vision, faith declaration & theme of the month',
      durationMinutes: 5,
      iconName: 'auto_awesome_outlined',
      payload: {'logoTemplateId': 'theme_banner'},
    ),
    PresetTemplateItem(
      id: 'welcome_emblem',
      type: ServiceCueType.logo,
      title: 'Welcome & Fellowship Emblem',
      subtitle: 'First-time visitors greeting & reception slide',
      durationMinutes: 5,
      iconName: 'handshake_outlined',
      payload: {'logoTemplateId': 'welcome_emblem'},
    ),
  ];

  static const List<PresetTemplateItem> defaultAlertPresets = [
    PresetTemplateItem(
      id: 'alert_nursery',
      type: ServiceCueType.alert,
      title: 'Nursery Call: Parent of Baby #12 please come to the nursery',
      subtitle: 'Lower-Third Marquee Ticker',
      durationMinutes: 3,
      payload: {'alertText': 'Nursery Call: Parent of Baby #12 please come to the nursery'},
    ),
    PresetTemplateItem(
      id: 'alert_vehicle',
      type: ServiceCueType.alert,
      title: 'Vehicle Notice: Silver Sedan blocking the entrance driveway',
      subtitle: 'Lower-Third Marquee Ticker',
      durationMinutes: 3,
      payload: {'alertText': 'Vehicle Notice: Silver Sedan blocking the entrance driveway'},
    ),
    PresetTemplateItem(
      id: 'alert_giving',
      type: ServiceCueType.alert,
      title: 'Giving: Tithes & Offerings can be transferred to First Bank',
      subtitle: 'Lower-Third Marquee Ticker',
      durationMinutes: 3,
      payload: {'alertText': 'Giving: Tithes & Offerings can be transferred to First Bank'},
    ),
    PresetTemplateItem(
      id: 'alert_welcome',
      type: ServiceCueType.alert,
      title: 'Welcome to all our first time worshippers today!',
      subtitle: 'Lower-Third Marquee Ticker',
      durationMinutes: 3,
      payload: {'alertText': 'Welcome to all our first time worshippers today!'},
    ),
  ];

  static List<ServicePlan> buildDefaultServicePlans() {
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final epoch = now.millisecondsSinceEpoch;

    return [
      ServicePlan(
        id: 'template_sunday_morning',
        title: 'Sunday Morning Celebration',
        theme: 'Faith Unshakable Series',
        leader: 'Pastor David & Worship Team',
        date: dateStr,
        createdAtEpochMs: epoch,
        updatedAtEpochMs: epoch,
        items: const [
          ServiceCueItem(
            id: 'cue_sun_1',
            type: ServiceCueType.countdown,
            title: 'Pre-Service Countdown (5m)',
            subtitle: 'Welcome to Sanctuary',
            durationMinutes: 5,
            notes: 'Start exactly 5 minutes before scheduled start time',
            payload: {'countdownSeconds': 300},
          ),
          ServiceCueItem(
            id: 'cue_sun_2',
            type: ServiceCueType.logo,
            title: 'Opening Emblem & Welcome',
            subtitle: 'Mcfan Sanctuary Identity',
            durationMinutes: 3,
            notes: 'Host opening prayer & call to worship',
            payload: {'logoTemplateId': 'emblem'},
          ),
          ServiceCueItem(
            id: 'cue_sun_3',
            type: ServiceCueType.song,
            title: 'Praise: Goodness of God',
            subtitle: 'Bethel Music / Jenn Johnson',
            durationMinutes: 8,
            notes: 'High energy; repeat chorus 2x on bridge',
            payload: {'songId': 'goodness-of-god'},
          ),
          ServiceCueItem(
            id: 'cue_sun_4',
            type: ServiceCueType.song,
            title: 'Worship: Way Maker',
            subtitle: 'Sinach / Leeland',
            durationMinutes: 10,
            notes: 'Transition into deep worship; cue chorus when leader signals',
            payload: {'songId': 'way-maker'},
          ),
          ServiceCueItem(
            id: 'cue_sun_5',
            type: ServiceCueType.header,
            title: 'Welcome & Pastoral Greetings',
            subtitle: 'Guest Recognition & Notices',
            durationMinutes: 5,
            notes: 'Display announcement slides if needed',
          ),
          ServiceCueItem(
            id: 'cue_sun_6',
            type: ServiceCueType.scripture,
            title: 'Hebrews 11:1-6',
            subtitle: 'Now faith is the substance of things hoped for...',
            durationMinutes: 4,
            notes: 'Congregational scripture reading',
            payload: {'scriptureRef': 'Hebrews 11:1', 'translation': 'KJV'},
          ),
          ServiceCueItem(
            id: 'cue_sun_7',
            type: ServiceCueType.header,
            title: 'Sermon / Message',
            subtitle: 'Living by Faith in Difficult Times',
            durationMinutes: 35,
            notes: 'Keep AI Auto-Push on or cue scriptures as cited',
          ),
          ServiceCueItem(
            id: 'cue_sun_8',
            type: ServiceCueType.logo,
            title: 'Tithes & Offering Ministration',
            subtitle: 'First Bank Giving Template',
            durationMinutes: 7,
            notes: 'Switch to giving template card on TV',
            payload: {'logoTemplateId': 'giving_first_bank'},
          ),
          ServiceCueItem(
            id: 'cue_sun_9',
            type: ServiceCueType.header,
            title: 'Benediction & Closing Fellowship',
            subtitle: 'Final blessing',
            durationMinutes: 3,
            notes: 'Play post-service background music and outro slides',
          ),
        ],
      ),
      ServicePlan(
        id: 'template_midweek_communion',
        title: 'Midweek Communion & Word',
        theme: 'Covenant Blessings',
        leader: 'Rev. Emmanuel',
        date: dateStr,
        createdAtEpochMs: epoch,
        updatedAtEpochMs: epoch,
        items: const [
          ServiceCueItem(
            id: 'cue_mid_1',
            type: ServiceCueType.countdown,
            title: 'Pre-Service Countdown (3m)',
            subtitle: 'Midweek Bible Study',
            durationMinutes: 3,
            notes: 'Prepare communion elements on altar table',
            payload: {'countdownSeconds': 180},
          ),
          ServiceCueItem(
            id: 'cue_mid_2',
            type: ServiceCueType.song,
            title: 'Hymn: Amazing Grace',
            subtitle: 'John Newton',
            durationMinutes: 6,
            notes: 'Congregational hymn',
            payload: {'songId': 'amazing-grace'},
          ),
          ServiceCueItem(
            id: 'cue_mid_3',
            type: ServiceCueType.scripture,
            title: '1 Corinthians 11:23-26',
            subtitle: 'For I have received of the Lord that which also I delivered unto you...',
            durationMinutes: 5,
            notes: 'Holy Communion ordinance scripture',
            payload: {'scriptureRef': '1 Corinthians 11:23', 'translation': 'KJV'},
          ),
          ServiceCueItem(
            id: 'cue_mid_4',
            type: ServiceCueType.header,
            title: 'Exhortation & Breaking of Bread',
            subtitle: 'Communion Distribution',
            durationMinutes: 20,
            notes: 'Soft instrumental worship in background',
          ),
          ServiceCueItem(
            id: 'cue_mid_5',
            type: ServiceCueType.header,
            title: 'Closing Prayer & Blessing',
            subtitle: 'Dismissal',
            durationMinutes: 4,
            notes: 'Closing prayer',
          ),
        ],
      ),
      ServicePlan(
        id: 'template_youth_encounter',
        title: 'Youth & Worship Encounter',
        theme: 'Ignite the Fire',
        leader: 'Youth Ministry Team',
        date: dateStr,
        createdAtEpochMs: epoch,
        updatedAtEpochMs: epoch,
        items: const [
          ServiceCueItem(
            id: 'cue_yth_1',
            type: ServiceCueType.countdown,
            title: 'Neon Glow Countdown (5m)',
            subtitle: 'Youth Service Starting',
            durationMinutes: 5,
            notes: 'Dynamic countdown',
            payload: {'countdownSeconds': 300},
          ),
          ServiceCueItem(
            id: 'cue_yth_2',
            type: ServiceCueType.song,
            title: 'Praise Set: 10,000 Reasons',
            subtitle: 'Matt Redman',
            durationMinutes: 12,
            notes: 'Full band intro',
            payload: {'songId': '10000-reasons'},
          ),
          ServiceCueItem(
            id: 'cue_yth_3',
            type: ServiceCueType.scripture,
            title: '1 Timothy 4:12',
            subtitle: 'Let no man despise thy youth...',
            durationMinutes: 3,
            notes: 'Youth theme verse',
            payload: {'scriptureRef': '1 Timothy 4:12', 'translation': 'KJV'},
          ),
          ServiceCueItem(
            id: 'cue_yth_4',
            type: ServiceCueType.header,
            title: 'Interactive Word & Altar Call',
            subtitle: 'Ignited for Purpose',
            durationMinutes: 30,
            notes: 'Altar ministry prayer',
          ),
        ],
      ),
    ];
  }
}
