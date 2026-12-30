import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:kupon_office_admin/features/admin/presentation/pages/admin_login_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_shell.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_dashboard_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_drivers_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_users_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_financeiro_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_suporte_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_driver_detail_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_recompensas_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_promocoes_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_driver_packages_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_planos_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_sos_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_configuracoes_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_map_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_cancelamentos_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_face_reviews_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_trips_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_app_releases_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_event_logs_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_contracts_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_employees_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_deliveries_page.dart';
import 'package:kupon_office_admin/features/admin/presentation/pages/admin_identity_verifications_page.dart';
import 'package:kupon_office_admin/core/auth/admin_access.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

Future<bool> _isAdmin() async {
  if (Supabase.instance.client.auth.currentUser == null) return false;
  await AdminAccess.instance.load();
  return AdminAccess.instance.isAdmin;
}

void invalidateAdminCache() {
  AdminAccess.instance.reset();
}

/// Permissão necessária para cada rota do painel.
String? _permissionForLocation(String location) {
  if (location == '/dashboard') return 'dashboard.view';
  if (location == '/motoristas') return 'drivers.view';
  if (location == '/usuarios' || location.startsWith('/motorista/')) {
    return 'users.view';
  }
  if (location == '/financeiro') return 'finance.view';
  if (location == '/suporte') return 'support.view';
  if (location == '/promocoes') return 'promotions.view';
  if (location == '/recompensas') return 'rewards.view';
  if (location == '/planos') return 'plans.view';
  if (location == '/pacotes') return 'packages.view';
  if (location == '/configuracoes') return 'settings.manage';
  if (location == '/sos') return 'sos.view';
  if (location == '/verificacoes') return 'face_reviews.view';
  if (location == '/cancelamentos') return 'cancellations.view';
  if (location == '/viagens') return 'trips.view';
  if (location == '/versoes') return 'releases.view';
  if (location == '/eventos') return 'events.view';
  if (location == '/contratos') return 'contracts.view';
  if (location == '/funcionarios') return 'employees.manage';
  if (location == '/entregas') return 'deliveries.view';
  if (location == '/identidade') return 'identity.view';
  return null;
}

const _orderedRoutes = <(String, String)>[
  ('/dashboard', 'dashboard.view'),
  ('/viagens', 'trips.view'),
  ('/motoristas', 'drivers.view'),
  ('/usuarios', 'users.view'),
  ('/entregas', 'deliveries.view'),
  ('/contratos', 'contracts.view'),
  ('/cancelamentos', 'cancellations.view'),
  ('/verificacoes', 'face_reviews.view'),
  ('/identidade', 'identity.view'),
  ('/financeiro', 'finance.view'),
  ('/planos', 'plans.view'),
  ('/pacotes', 'packages.view'),
  ('/promocoes', 'promotions.view'),
  ('/recompensas', 'rewards.view'),
  ('/suporte', 'support.view'),
  ('/sos', 'sos.view'),
  ('/funcionarios', 'employees.manage'),
  ('/eventos', 'events.view'),
  ('/versoes', 'releases.view'),
  ('/configuracoes', 'settings.manage'),
];

String? _firstAllowedRoute() {
  for (final (path, permission) in _orderedRoutes) {
    if (AdminAccess.instance.has(permission)) return path;
  }
  return null;
}

final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/login',
  redirect: (context, state) async {
    final session = Supabase.instance.client.auth.currentSession;
    final loggedIn = session != null;
    final onLogin = state.matchedLocation == '/login';

    if (!loggedIn && !onLogin) return '/login';
    if (loggedIn) {
      final admin = await _isAdmin();
      if (!admin) {
        if (!onLogin) return '/login';
        return null;
      }
      final required = _permissionForLocation(state.matchedLocation);
      if (required != null && !AdminAccess.instance.has(required)) {
        return _firstAllowedRoute() ?? '/login';
      }
      if (onLogin) {
        final first = _firstAllowedRoute();
        if (first == null) return null;
        return first;
      }
    }

    return null;
  },
  routes: [
    GoRoute(
      path: '/login',
      builder: (context, state) => const AdminLoginPage(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AdminShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/dashboard',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminDashboardPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/motoristas',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminDriversPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/usuarios',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminUsersPage()),
            ),
            GoRoute(
              path: '/motorista/:id',
              builder: (context, state) =>
                  AdminDriverDetailPage(driverId: state.pathParameters['id']!),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/financeiro',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminFinanceiroPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/suporte',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminSuportePage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/promocoes',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminPromocoesPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/recompensas',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminRecompensasPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/planos',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminPlanosPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/pacotes',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminDriverPackagesPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/configuracoes',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminConfiguracoesPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/sos',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminSosPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/verificacoes',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminFaceReviewsPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/cancelamentos',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminCancelamentosPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/viagens',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminTripsPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/versoes',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminAppReleasesPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/eventos',
              pageBuilder: (context, state) => NoTransitionPage(
                child: AdminEventLogsPage(
                  initialQuery: state.uri.queryParameters['q'] ?? '',
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/contratos',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminContractsPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/funcionarios',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminEmployeesPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/entregas',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: AdminDeliveriesPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/identidade',
              pageBuilder: (context, state) => const NoTransitionPage(
                child: AdminIdentityVerificationsPage(),
              ),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/mapa',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AdminMapPage(),
    ),
  ],
);
