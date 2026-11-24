/// Rules for usernames. A username is a second way to log in: the app looks the
/// email address up from it, then signs in with that email and the password.
///
/// The same pattern is enforced by `firestore.rules`, so a client that skips
/// this check still cannot store an invalid username.
library;

const int kUsernameMinLength = 3;
const int kUsernameMaxLength = 20;

const String kUsernameRequiredMessage = 'Enter a username.';
const String kUsernameLengthMessage =
    'Username must be 3 to 20 characters.';
const String kUsernameCharactersMessage =
    'Use only letters, numbers, dots and underscores.';
const String kUsernameTakenMessage = 'This username is already taken.';

final RegExp _allowed = RegExp(r'^[a-z0-9_.]+$');

/// The stored form: trimmed, lower case, without a leading "@". Usernames are
/// not case sensitive, so "Aina_99" and "aina_99" are the same name.
String normalizeUsername(String value) {
  final trimmed = value.trim().toLowerCase();
  return trimmed.startsWith('@') ? trimmed.substring(1) : trimmed;
}

/// True when what the student typed on a login or find-account screen is an
/// email address rather than a username. A username never contains "@" apart
/// from an optional leading one ("@aina"), whereas an email address always has
/// text before its "@".
bool looksLikeEmail(String value) => value.trim().indexOf('@') > 0;

/// Why [value] cannot be a username, or null when it can.
String? validateUsername(String? value) {
  final username = normalizeUsername(value ?? '');
  if (username.isEmpty) return kUsernameRequiredMessage;
  if (username.length < kUsernameMinLength ||
      username.length > kUsernameMaxLength) {
    return kUsernameLengthMessage;
  }
  if (!_allowed.hasMatch(username)) return kUsernameCharactersMessage;
  return null;
}

/// Hides the middle of an email address ("ni*****@gmail.com") so it can be
/// shown without giving the whole address away.
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return email;
  final name = email.substring(0, at);
  final shown = name.length <= 2 ? name.substring(0, 1) : name.substring(0, 2);
  return '$shown${'*' * (name.length - shown.length).clamp(1, 8)}${email.substring(at)}';
}
