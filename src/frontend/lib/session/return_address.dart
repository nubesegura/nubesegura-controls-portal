const String controlsPath = '/controls';
const String exceptionsPath = '/exceptions';

/// The form of a new exception: the same address whatever it holds.
const String registrationPath = '/exceptions/new';
const String signedOutPath = '/signed-out';
const String loginFailedPath = '/login-failed';

/// The screen to open after the login, taken from the fragment of an address.
///
/// Only screens of this application are accepted, and nothing about an
/// exception (filters or identifiers) is kept.
String safeReturnPath(String fragment) {
  final Uri? uri = Uri.tryParse(fragment);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      !uri.path.startsWith('/') ||
      !isReadable(uri)) {
    return controlsPath;
  }
  return switch (uri.pathSegments) {
    ['exceptions', 'new'] => registrationPath,
    ['exceptions', ...] => exceptionsPath,
    ['controls'] || ['controls', _] => Uri(
      path: uri.path,
      query: uri.hasQuery ? uri.query : null,
    ).toString(),
    _ => controlsPath,
  };
}

/// False when the percent encoding of an address is not text.
bool isReadable(Uri uri) {
  try {
    uri.pathSegments;
    uri.queryParametersAll;
    return true;
  } on FormatException {
    return false;
  }
}
