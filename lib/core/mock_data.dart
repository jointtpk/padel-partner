import 'package:flutter/material.dart';
import 'models/player.dart';
import 'models/game.dart';
import 'models/booking.dart';
import 'models/friend.dart';

// ─── Players ─────────────────────────────────────────────────────────────────
// Real users will be added once backend integration ships.
// kPlayers is intentionally empty so the app shows live data only.
const kPlayers = <Player>[];

/// Snapshots of remote players (e.g. join-request authors from other devices).
/// Populated by `GameSyncService` listeners; consumed transparently by
/// `playerById` so existing UI code keeps working without changes.
final Map<String, Player> kRemotePlayers = {};

void registerRemotePlayer(Player p) {
  kRemotePlayers[p.id] = p;
}

Player? playerById(String id) {
  if (id == kMe.id) return kMe;
  try {
    return kPlayers.firstWhere((p) => p.id == id);
  } catch (_) {
    return kRemotePlayers[id];
  }
}

// Default placeholder used until the user finishes sign-up.
const _kDefaultUser = Player(
  id: 'me',
  name: 'You',
  handle: '@you',
  level: 1.0,
  tier: 'rookie',
  badge: 'Rookie',
  avatarColor: Color(0xFFD5C7FF),
  initials: 'YO',
  city: '',
  wins: 0,
  games: 0,
  age: 0,
  gender: 'M',
);

/// Stands in for a player whose profile hasn't been received.
Player unknownPlayer(String uid) =>
    _kDefaultUser.copyWith(id: uid, name: 'Player', handle: '', initials: '?');

// Mutable: AppController.updateCurrentUser keeps this in sync so legacy
// (non-reactive) reads of kMe still see the latest profile.
Player kMe = _kDefaultUser;

// ─── Games ───────────────────────────────────────────────────────────────────
// Real games are hosted via the host flow and synced through Firestore.
// kGames stays empty — no seeded entries.
const kGames = <Game>[];

// ─── Initial store state ──────────────────────────────────────────────────────
const kInitialBookings    = <Booking>[];
const kInitialFriends     = <FriendEntry>[];
const kInitialRequests    = <String, List<JoinRequest>>{};
const kInitialGameChats   = <String, List<ChatMessage>>{};
const kInitialFriendChats = <String, List<ChatMessage>>{};

// Pakistan cities + areas
const kPkCities = [
  'Karachi', 'Lahore', 'Islamabad', 'Rawalpindi', 'Faisalabad',
  'Multan', 'Peshawar', 'Quetta', 'Sialkot', 'Hyderabad', 'Gujranwala',
];

/// Roughly the middle of each city (latitude, longitude), for opening the map.
const kPkCityCenters = <String, (double, double)>{
  'Karachi': (24.8607, 67.0011),
  'Lahore': (31.5204, 74.3587),
  'Islamabad': (33.6844, 73.0479),
  'Rawalpindi': (33.5651, 73.0169),
  'Faisalabad': (31.4504, 73.1350),
  'Multan': (30.1575, 71.5249),
  'Peshawar': (34.0151, 71.5249),
  'Quetta': (30.1798, 66.9750),
  'Sialkot': (32.4945, 74.5229),
  'Hyderabad': (25.3960, 68.3578),
  'Gujranwala': (32.1877, 74.1945),
};

const kPkAreas = <String, List<String>>{
  'Karachi': [
    'DHA Phase 1', 'DHA Phase 2', 'DHA Phase 3', 'DHA Phase 4', 'DHA Phase 5',
    'DHA Phase 6', 'DHA Phase 7', 'DHA Phase 8', 'Clifton', 'Clifton Block 5',
    'Clifton Block 9', 'PECHS', 'Gulshan-e-Iqbal', 'North Nazimabad',
    'Bahria Town', 'Bahria Icon', 'Malir', 'Korangi', 'Saddar', 'Landhi',
  ],
  'Lahore': [
    'DHA Phase 1', 'DHA Phase 2', 'DHA Phase 3', 'DHA Phase 4', 'DHA Phase 5',
    'DHA Phase 6', 'Bahria Town Lahore', 'Gulberg', 'Model Town', 'Garden Town',
    'Johar Town', 'Township', 'Wapda Town', 'Cantt',
  ],
  'Islamabad': [
    'F-6', 'F-7', 'F-8', 'F-10', 'F-11', 'G-8', 'G-9', 'G-11',
    'DHA Islamabad', 'Bahria Town Islamabad', 'Blue Area', 'Margalla Hills',
    'E-11', 'I-8', 'I-10',
  ],
  'Rawalpindi': [
    'Bahria Town Rawalpindi', 'Saddar', 'Cantt', 'Chaklala', 'Westridge',
  ],
  'Faisalabad': ['Canal Road', 'Gulberg', 'Susan Road', 'Madina Town'],
  'Multan': ['Cantt', 'Gulgasht', 'Shah Rukn-e-Alam'],
  'Peshawar': ['University Town', 'Hayatabad', 'Cantt'],
  'Quetta': ['Cantt', 'Satellite Town'],
};
