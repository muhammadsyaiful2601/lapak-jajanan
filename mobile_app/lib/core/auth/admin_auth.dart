String? adminAuthRedirect({
  required String path,
  required String location,
  required bool isConfigured,
  required bool isAuthenticated,
  required bool isAdmin,
}) {
  if (!isConfigured) return null;

  if (path == '/admin-access-denied') {
    if (!isAuthenticated) return '/login';
    if (isAdmin) return '/';
    return null;
  }

  if (path == '/login' && isAuthenticated && isAdmin) {
    final requestedLocation = Uri.tryParse(location)?.queryParameters['from'];
    if (requestedLocation != null) {
      return adminRedirectDestination(requestedLocation);
    }
  }

  if (!requiresAdminRole(path)) return null;
  if (!isAuthenticated) {
    return Uri(path: '/login', queryParameters: {'from': location}).toString();
  }
  if (!isAdmin) return '/admin-access-denied';
  return null;
}

bool hasAdminRole(Map<String, dynamic>? appMetadata) =>
    appMetadata?['role'] == 'admin';

bool requiresAdminRole(String path) =>
    path == '/' || path.startsWith('/admin/');

String adminRedirectDestination(String? location) {
  if (location == null) return '/';
  final uri = Uri.tryParse(location);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return '/';
  return requiresAdminRole(uri.path) ? uri.toString() : '/';
}
