import 'package:flutter/material.dart';

import '../../../models/pos_role.dart';
import '../../../services/pos_operations_service.dart';

/// POS sub-routes (synced with `/admin/pos/...` on web).
enum PosRoute {
  home('/admin/pos'),
  dineIn('/admin/pos/dine-in'),
  pendingPickup('/admin/pos/pending-pickup'),
  previousOrders('/admin/pos/previous-orders'),
  orders('/admin/pos/orders'),
  handoff('/admin/pos/driver-handoff'),
  shiftClose('/admin/pos/shift-close'),
  reports('/admin/pos/reports'),
  voidOrders('/admin/pos/void-orders'),
  staff('/admin/pos/staff'),
  menu('/admin/pos/menu'),
  approvals('/admin/pos/approvals'),
  kitchenVoidLiabilities('/admin/pos/kitchen-void-liabilities'),
  drawerExpenses('/admin/pos/drawer-expenses');

  const PosRoute(this.path);

  final String path;

  static PosRoute fromPath(String? raw) {
    final normalized = (raw ?? '').trim();
    if (normalized.startsWith('/admin/orders')) {
      return PosRoute.orders;
    }
    if (normalized.isEmpty || normalized == '/admin/pos') {
      return PosRoute.home;
    }
    for (final route in PosRoute.values) {
      if (route.path == normalized) return route;
    }
    return PosRoute.home;
  }
}

enum PosSidebarAction {
  navigate,
  openShiftCloseModal,
  openPrinterSettings,
  logout,
}

class PosSidebarMenuItem {
  const PosSidebarMenuItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.requiredPermission,
    required this.route,
    this.action = PosSidebarAction.navigate,
  });

  final String id;
  final IconData icon;
  final String label;
  final String requiredPermission;
  final PosRoute route;
  final PosSidebarAction action;
}

/// Maps cashier permissions to POS sidebar entries.
abstract final class PosMenuCatalog {
  static const allItems = <PosSidebarMenuItem>[
    PosSidebarMenuItem(
      id: 'pos_home',
      icon: Icons.point_of_sale,
      label: 'نقطة البيع / تسجيل الطلبات',
      requiredPermission: PosPermissionKeys.posAccess,
      route: PosRoute.home,
    ),
    PosSidebarMenuItem(
      id: 'dine_in',
      icon: Icons.table_restaurant,
      label: 'طاولات الصالة',
      requiredPermission: PosPermissionKeys.processOrders,
      route: PosRoute.dineIn,
    ),
    PosSidebarMenuItem(
      id: 'pending_pickup',
      icon: Icons.pause_circle_outline,
      label: 'الطلبات المعلّقة',
      requiredPermission: PosPermissionKeys.processOrders,
      route: PosRoute.pendingPickup,
    ),
    PosSidebarMenuItem(
      id: 'previous_orders',
      icon: Icons.history_rounded,
      label: 'الطلبات السابقة',
      requiredPermission: PosPermissionKeys.processOrders,
      route: PosRoute.previousOrders,
    ),
    PosSidebarMenuItem(
      id: 'online_orders',
      icon: Icons.language_outlined,
      label: 'طلبات الموقع / العملاء',
      requiredPermission: PosPermissionKeys.receiveOnlineOrders,
      route: PosRoute.orders,
    ),
    PosSidebarMenuItem(
      id: 'driver_handoff',
      icon: Icons.payments_outlined,
      label: 'استلام من السائق / دفع التوصيل',
      requiredPermission: PosPermissionKeys.receiveOnlineOrders,
      route: PosRoute.handoff,
    ),
    PosSidebarMenuItem(
      id: 'printer_settings',
      icon: Icons.print_outlined,
      label: 'إعدادات الطابعة',
      requiredPermission: PosPermissionKeys.posAccess,
      route: PosRoute.home,
      action: PosSidebarAction.openPrinterSettings,
    ),
    PosSidebarMenuItem(
      id: 'close_shift',
      icon: Icons.lock_clock,
      label: 'إغلاق الوردية',
      requiredPermission: PosPermissionKeys.closeShift,
      route: PosRoute.shiftClose,
      action: PosSidebarAction.openShiftCloseModal,
    ),
    PosSidebarMenuItem(
      id: 'logout',
      icon: Icons.logout,
      label: 'تسجيل الخروج',
      requiredPermission: PosPermissionKeys.posAccess,
      route: PosRoute.home,
      action: PosSidebarAction.logout,
    ),
    PosSidebarMenuItem(
      id: 'shift_reports',
      icon: Icons.receipt_long_outlined,
      label: 'تقارير الوردية',
      requiredPermission: PosPermissionKeys.viewShiftReports,
      route: PosRoute.reports,
    ),
    PosSidebarMenuItem(
      id: 'drawer_expenses',
      icon: Icons.savings_outlined,
      label: 'مصروفات درج الكاشير',
      requiredPermission: PosPermissionKeys.processOrders,
      route: PosRoute.drawerExpenses,
    ),
    PosSidebarMenuItem(
      id: 'void_orders',
      icon: Icons.cancel_outlined,
      label: 'إلغاء الطلبات (Void)',
      requiredPermission: PosPermissionKeys.voidOrders,
      route: PosRoute.voidOrders,
    ),
    PosSidebarMenuItem(
      id: 'remote_approvals',
      icon: Icons.verified_user_outlined,
      label: 'طلبات الموافقة عن بُعد',
      requiredPermission: PosPermissionKeys.managerOverride,
      route: PosRoute.approvals,
    ),
    PosSidebarMenuItem(
      id: 'kitchen_void_liabilities',
      icon: Icons.rule_folder_outlined,
      label: 'مسؤوليات إلغاء المطبخ',
      requiredPermission: PosPermissionKeys.processOrders,
      route: PosRoute.kitchenVoidLiabilities,
    ),
    PosSidebarMenuItem(
      id: 'manage_staff',
      icon: Icons.groups_outlined,
      label: 'إدارة الموظفين / إضافة كاشير',
      requiredPermission: PosPermissionKeys.manageStaff,
      route: PosRoute.staff,
    ),
    PosSidebarMenuItem(
      id: 'manage_menu',
      icon: Icons.restaurant_menu,
      label: 'إدارة المنيو والأصناف',
      requiredPermission: PosPermissionKeys.manageMenu,
      route: PosRoute.menu,
    ),
  ];

  static List<PosSidebarMenuItem> visibleItems({
    bool tableManagementEnabled = false,
    bool showLogout = false,
  }) {
    final pos = PosOperationsService.instance;
    return allItems.where((item) {
      if (item.action == PosSidebarAction.logout && !showLogout) {
        return false;
      }
      if (item.route == PosRoute.dineIn && !tableManagementEnabled) {
        return false;
      }
      if (item.action == PosSidebarAction.openPrinterSettings) {
        return pos.allows(PosPermissionKeys.posAccess) ||
            pos.allows(PosPermissionKeys.processOrders);
      }
      if (item.requiredPermission == PosPermissionKeys.posAccess) {
        return pos.allows(PosPermissionKeys.posAccess) ||
            pos.allows(PosPermissionKeys.processOrders);
      }
      if (item.requiredPermission == PosPermissionKeys.processOrders) {
        return pos.allows(PosPermissionKeys.processOrders) ||
            pos.allows(PosPermissionKeys.posAccess);
      }
      if (item.requiredPermission == PosPermissionKeys.receiveOnlineOrders) {
        return pos.allows(PosPermissionKeys.receiveOnlineOrders);
      }
      if (item.route == PosRoute.approvals) {
        return pos.canReviewRemoteApprovals();
      }
      if (item.route == PosRoute.kitchenVoidLiabilities) {
        return pos.canReviewRemoteApprovals() ||
            pos.allows(PosPermissionKeys.processOrders) ||
            pos.allows(PosPermissionKeys.posAccess);
      }
      return pos.allows(item.requiredPermission);
    }).toList(growable: false);
  }
}
