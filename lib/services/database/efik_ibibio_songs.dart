import '../../models/models.dart';

/// Curated Efik/Ibibio worship & praise pack, seeded into `custom_songs`
/// (see [SongEngine._ensureEfikSongsSeeded]).
///
/// LYRIC PROVENANCE — every non-title line here is sourced, not invented:
/// - Hymn lines ("Obong Ke'kere Mi" verse, "Andiyanga Mi" chorus) come from
///   the Efik hymn book (Nwed Ikwo No. 236) and published hymn transcriptions.
/// - Choruses marked as medley lines are transcribed from published Efik/
///   Ibibio worship medleys (Ity'praise, ladymelodysalt, congregational
///   medleys) with their English glosses as published alongside them.
/// - Songs whose full lyrics could NOT be verified ship with a title-only
///   chorus (the title phrase itself + its translation) rather than guessed
///   verses. They are marked `// title-only` below — extend them from a
///   trusted source rather than inventing lines.
///
/// English glosses in parentheses render via the app's built-in
/// ParsedLyricLine trailing-parenthesis translation display.
final List<SongItem> kEfikIbibioSongs = [
  // ── DEEP WORSHIP ────────────────────────────────────────────────────────
  const SongItem(
    id: 'song-custom-efik-sosongo',
    title: 'Sosongo (Thank You)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      SongSection(
        name: 'Chorus',
        lines: [
          'Obong mmi amanam, sosongo (My Lord, You have done well — thank You)',
          'Obong mmi amanam, sosongo',
          "Se nke bengede afo'menam, sosongo (What I asked of You, You have done — thank You)",
          "Se nke bengede afo'menam, sosongo",
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-afo-modot-ekom',
    title: 'Afo Modot Ekom (You Are Worthy of Praise)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Afo modot itoro (You are worthy of praise)',
          'Abasi ibom ke enyong',
          'Afo edi Edidem ke nsinsi obong (You are King in the holy place)',
          'Afo modot itoro',
        ],
      ),
    ],
  ),
  // title-only: no verifiable full lyrics found — extend from a trusted
  // source before projecting beyond the chorus.
  SongItem(
    id: 'song-custom-efik-ibagha-siba',
    title: "Ibagha S'iba Nt'Afo (There Is None Like You)",
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          "Ibagha s'iba nt'Afo (There is none like You)",
          "Ibagha s'iba nt'Afo",
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-obong-kekere-mi',
    title: "Obong Ke'kere Mi (God Is Mindful of Me)",
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Verse 1',
        lines: [
          "K'ufot idomo esimde mi (In the middle of the troubles around me)",
          "K'ufot kpukpru afanikong (In the middle of every storm)",
          "Nkpo kiet k'ami nnim nte (One thing I know for sure)",
          "Afo k'ekere mi (You are mindful of me)",
        ],
      ),
      const SongSection(
        name: 'Chorus',
        lines: [
          "Obong k'ekere mi (God is mindful of me)",
          "Obong k'ekere mi",
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-andiyanga-mi',
    title: 'Andiyanga Mi (My Saviour)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Obong memenere ukpong mi no fi (Lord, You gave Your life for me)',
          'Koro afo edide Abasi (Because You are God)',
          'Andiyanga mi (My Saviour)',
          'Andiyanga mi',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-enye-modot-itoro',
    title: 'Enye Modot Itoro (He Is Worthy of Praise)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Yak etoro Enye, amen (Let us praise Him, amen)',
          'Yak etoro Enye, amen',
          'Yak etoro Enye emi odude ke nsinsi, amen (Let us praise Him who sits in the holy place, amen)',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-abasi-amanam',
    title: 'Abasi Amanam (God, You Have Done Well)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Amanam Eyen Abasi, amanam (You have done well, Son of God)',
          'Amanam Eyen Abasi, sosongo o (You have done well, Son of God — thank You)',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-ima-abasi-ye-owo',
    title: 'Ima Abasi Ye Owo (The Love of God to Man)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Ima Abasi ye owo (The love of God for man)',
          'Ima Abasi ye owo',
          'Sese mmandima Abasi (Behold those who love God)',
        ],
      ),
    ],
  ),
  // title-only
  SongItem(
    id: 'song-custom-efik-afomboro-akan-duop',
    title: "Afo'mboro Akañ Duop (You Answered Me Ten Times)",
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          "Afo'mboro akañ duop (You answered me ten times)",
          "Afo'mboro akañ duop",
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-edidem-mme-edidem',
    title: 'Edidem Mme Edidem (King of Kings)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Edidem mme Edidem (King of kings)',
          'Enye edi Edidem ke nsinsi (He is King in the holy place)',
          'Toro Edidem Ubong (Praise the King of glory)',
        ],
      ),
    ],
  ),

  // ── HIGH-ENERGY PRAISE ──────────────────────────────────────────────────
  SongItem(
    id: 'song-custom-efik-abasi-ofon-iso',
    title: 'Abasi Ofon Iso (God Is Good)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Abasi ofon oh ye ami (God is good to me)',
          'Abasi ofon oh ye ami',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-eyak-eno-ekom',
    title: 'Eyak Eno Ekom (Let Us Give Praise)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Eyak eno ekom (Let us give praise)',
          'Hallelujah x3',
          'Etoro enyene Jehovah (Praise belongs to Jehovah)',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-afo-kedi-edidem',
    title: "Afo K'edi Edidem (You Are the King)",
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          "Afo k'edi Edidem (You are the King)",
          'Afo edi Edidem ke nsinsi obong (You are King in the holy place)',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-sia-modot-itoro',
    title: 'Sia Modot Itoro (Because You Are Worthy of Praise)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Sia modot itoro (Because You are worthy of praise)',
          'Afo modot itoro, Abasi ibom ke enyong (You are worthy of praise, God on high)',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-kpukpru-owo-hallelujah',
    title: 'Kpukpru Owo Kwo Hallelujah (Everybody Sing Hallelujah)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Kpukpru owo, kwo Hallelujah (Everybody sing Hallelujah)',
          'Hallelujah x3',
          'Yak ubong eyene Ete, Hallelujah (Let glory be to the Father, Hallelujah)',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-ekom-do-itoro-do',
    title: 'Ekom Do Itoro Do (Praise and Glory Belong to You)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Ekom do, itoro do (Glory and praise belong to You)',
          'Bo ekom ke Afo, omodot se etorode (Give You glory — You are worthy of our praise)',
        ],
      ),
    ],
  ),
  // title-only
  SongItem(
    id: 'song-custom-efik-idara-nnyin-omodot',
    title: 'Idara Nnyin Omodot (Our Joy Is Complete)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Idara nnyin omodot (Our joy is complete)',
          'Idara nnyin omodot',
        ],
      ),
    ],
  ),

  // ── BONUS: additional popular verified songs ────────────────────────────
  SongItem(
    id: 'song-custom-efik-ami-mmedi-ndikom',
    title: 'Ami Mmedi Ndikom Obong Sosongo (I Have Come to Thank God)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Ami mmedi ndikom Obong, sosongo (I have come to thank God)',
          'Ami mmedi ndikom Obong, sosongo',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-ndi-ata-eyan-ntiense',
    title: 'Ndi Ata Eyan Ntiense (We Are Grateful)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Ndi ata eyan ntiense ooo (We are very grateful)',
          'Ndi ata eyan ntiense ooo',
          'Ntiense akpaniko (Greatly grateful)',
        ],
      ),
      const SongSection(
        name: 'Verse 1',
        lines: [
          'Nka ntiense eno uyoo ese Ubong eyene Jehovah',
          'Ata Ubong enyene Abasi, amen (All glory belongs to God, amen)',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-afo-modot-ubong',
    title: 'Afo Modot Ubong (You Are Worthy of the Glory)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Worship',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Afo modot ubong (You are worthy of glory)',
          'Afo modot ubong',
          'Ketide se afo namde',
        ],
      ),
    ],
  ),
  SongItem(
    id: 'song-custom-efik-jesus-edi-obong',
    title: 'Jesus Edi Obong (Jesus Is King)',
    artist: 'Efik-Ibibio Traditional',
    key: 'C',
    category: 'Praise',
    sections: [
      const SongSection(
        name: 'Chorus',
        lines: [
          'Jesus edi Obong, hallelujah (Jesus is King, hallelujah)',
          'Jesus edi Obong, hallelujah',
          'Ederimbot eyimede ye mmo mi yimede (Heaven, and all who dwell in it)',
          'Jesus edi Obong, hallelujah',
        ],
      ),
    ],
  ),
];
