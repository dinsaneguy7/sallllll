import 'package:material_ui/material_ui.dart';

import '../domain/services/app_controller.dart';
import '../presentation/analytics/admin_analytics_screen.dart';
import '../presentation/auth/admin_login_screen.dart';
import '../presentation/auth/admin_register_screen.dart';
import '../presentation/dashboard/owner_dashboard_screen.dart';
import '../presentation/kiosk/customer_kiosk_screen.dart';
import '../presentation/kiosk/public_qr_kiosk_screen.dart';
import '../presentation/setup/business_form_screen.dart';
import '../presentation/setup/co_owners_screen.dart';
import '../presentation/setup/service_tree_screen.dart';
import '../presentation/setup/setup_hub_screen.dart';
import '../presentation/setup/setup_preview_screen.dart';
import '../presentation/setup/staff_list_screen.dart';
import '../presentation/staff/staff_login_screen.dart';
import '../presentation/superadmin/superadmin_console_screen.dart';
import '../presentation/welcome/welcome_screen.dart';

class AppRoutes {
  static const welcome = '/';
  static const register = '/register';
  static const login = '/login';
  static const setupHub = '/setup';
  static const business = '/setup/business';
  static const services = '/setup/services';
  static const staff = '/setup/staff';
  static const coOwners = '/setup/co-owners';
  static const preview = '/setup/preview';
  static const dashboard = '/dashboard';
  static const analytics = '/analytics';
  static const syncSettings = '/settings/sync';
  static const superadmin = '/superadmin';
  static const kiosk = '/kiosk';
  static const publicKioskPrefix = '/k/';
  static const staffLogin = '/staff-login';

  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    required AppController controller,
  }) {
    final args = settings.arguments;
    final fromRegister = args is Map && args['fromRegister'] == true;
    final routeName = settings.name ?? welcome;
    if (routeName.startsWith(publicKioskPrefix) &&
        routeName.length > publicKioskPrefix.length) {
      final pfx = routeName.substring(publicKioskPrefix.length).split('/').first;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => PublicQrKioskScreen(prefix: pfx),
      );
    }

    switch (settings.name) {
      case welcome:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const WelcomeScreen(),
        );
      case register:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AdminRegisterScreen(),
        );
      case login:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AdminLoginScreen(),
        );
      case setupHub:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SetupHubScreen(),
        );
      case business:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => BusinessFormScreen(wizardMode: fromRegister),
        );
      case services:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const ServiceTreeScreen(),
        );
      case staff:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const StaffListScreen(),
        );
      case coOwners:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const CoOwnersScreen(),
        );
      case preview:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SetupPreviewScreen(),
        );
      case dashboard:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const OwnerDashboardScreen(),
        );
      case analytics:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AdminAnalyticsScreen(),
        );
      case syncSettings:
      case superadmin:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SuperadminConsoleScreen(),
        );
      case kiosk:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const CustomerKioskScreen(),
        );
      case staffLogin:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const StaffLoginScreen(),
        );
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const WelcomeScreen(),
        );
    }
  }
}
