import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../models/user_profile.dart';
import 'intellicareer_logo.dart';

/// Displays a consistent sign-out confirmation dialog across all dashboards
/// and Settings pages. Returns `true` only when the user confirms sign out.
Future<bool> showSignOutConfirmationDialog(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('sign_out_confirmation_dialog'),
      backgroundColor: dialogContext.appSurface,
      title: Text(
        'Sign Out',
        style: TextStyle(
          color: dialogContext.appTextPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
      ),
      content: Text(
        'Are you sure you want to sign out of your IntelliCareer session?',
        style: TextStyle(color: dialogContext.appTextSecondary, fontSize: 14),
      ),
      actions: [
        TextButton(
          key: const Key('cancel_sign_out_button'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          key: const Key('confirm_sign_out_button'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.errorRed,
            foregroundColor: AppColors.white,
            minimumSize: const Size(120, 42),
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          icon: const Icon(Icons.logout_rounded, size: 17),
          label: const Text('Sign Out'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Represents a single role-specific navigation destination in [PortalShell].
class PortalNavItem {
  const PortalNavItem({
    required this.id,
    required this.navLabel,
    required this.title,
    required this.icon,
    this.itemKey,
  });

  final String id;
  final String navLabel;
  final String title;
  final IconData icon;
  final Key? itemKey;
}

/// Shared responsive dashboard shell used consistently across all IntelliCareer
/// role-based portals (Student, Student Coordinator, Staff Advisor, Placement
/// Coordinator, and Administrator).
class PortalShell extends StatefulWidget {
  const PortalShell({
    super.key,
    required this.user,
    required this.navItems,
    required this.activeId,
    required this.pageTitle,
    required this.onSelectItem,
    required this.onLogout,
    required this.body,
    this.displayName,
    this.roleLabel,
    this.titleKey,
    this.showBackButton = false,
    this.onBack,
    this.onOpenNotifications,
    this.onOpenProfile,
    this.onOpenSettings,
    this.headerActions = const [],
    this.logoutLabel = 'Sign Out',
    this.accountMenuSignOutOnly = false,
    this.desktopBreakpoint = 960,
    this.expandedWidth = 256,
    this.collapsedWidth = 76,
    this.confirmSignOut = true,
  });

  final UserProfile user;
  final String? displayName;
  final String? roleLabel;
  final List<PortalNavItem> navItems;
  final String activeId;
  final String pageTitle;
  final Key? titleKey;
  final ValueChanged<String> onSelectItem;
  final VoidCallback onLogout;
  final Widget body;
  final bool showBackButton;
  final VoidCallback? onBack;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenSettings;
  final List<Widget> headerActions;
  final String logoutLabel;
  final bool accountMenuSignOutOnly;
  final double desktopBreakpoint;
  final double expandedWidth;
  final double collapsedWidth;
  final bool confirmSignOut;

  @override
  State<PortalShell> createState() => _PortalShellState();
}

class _PortalShellState extends State<PortalShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _sidebarCollapsed = false;

  void _handleSelect(String id) {
    widget.onSelectItem(id);
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleSignOutRequest() async {
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
    if (!widget.confirmSignOut) {
      widget.onLogout();
      return;
    }
    final confirmed = await showSignOutConfirmationDialog(context);
    if (!confirmed || !mounted) return;
    widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= widget.desktopBreakpoint;
        final isCompactMobile = constraints.maxWidth < 560;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: context.appScaffoldBg,
          drawer: isDesktop
              ? null
              : Drawer(
                  backgroundColor: context.appSurface,
                  child: SafeArea(
                    child: _SidebarContent(
                      navItems: widget.navItems,
                      activeId: widget.activeId,
                      collapsed: false,
                      showCollapseButton: false,
                      isDrawer: true,
                      roleLabel: widget.roleLabel,
                      logoutLabel: widget.logoutLabel,
                      onToggleCollapse: () {},
                      onCloseDrawer: () => Navigator.of(context).pop(),
                      onSelectItem: _handleSelect,
                      onLogout: _handleSignOutRequest,
                    ),
                  ),
                ),
          body: Row(
            children: [
              if (isDesktop)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  width: _sidebarCollapsed
                      ? widget.collapsedWidth
                      : widget.expandedWidth,
                  decoration: BoxDecoration(
                    color: context.appSurface,
                    border: Border(
                      right: BorderSide(color: context.appBorder, width: 1),
                    ),
                  ),
                  child: ClipRect(
                    child: SafeArea(
                      child: LayoutBuilder(
                        builder: (context, sidebarConstraints) {
                          final showExpanded =
                              !_sidebarCollapsed &&
                              sidebarConstraints.maxWidth >= 170;
                          return _SidebarContent(
                            navItems: widget.navItems,
                            activeId: widget.activeId,
                            collapsed: !showExpanded,
                            showCollapseButton: true,
                            isDrawer: false,
                            roleLabel: widget.roleLabel,
                            logoutLabel: widget.logoutLabel,
                            onToggleCollapse: () {
                              setState(
                                () => _sidebarCollapsed = !_sidebarCollapsed,
                              );
                            },
                            onCloseDrawer: () {},
                            onSelectItem: _handleSelect,
                            onLogout: _handleSignOutRequest,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  children: [
                    _PortalTopBar(
                      title: widget.pageTitle,
                      titleKey: widget.titleKey,
                      user: widget.user,
                      displayName: widget.displayName,
                      roleLabel: widget.roleLabel,
                      isDesktop: isDesktop,
                      isCompactMobile: isCompactMobile,
                      showBackButton:
                          widget.showBackButton && widget.onBack != null,
                      onBack: widget.onBack,
                      onOpenDrawer: () =>
                          _scaffoldKey.currentState?.openDrawer(),
                      onOpenNotifications: widget.onOpenNotifications,
                      onOpenProfile: widget.onOpenProfile,
                      onOpenSettings: widget.onOpenSettings,
                      headerActions: widget.headerActions,
                      onLogout: _handleSignOutRequest,
                      accountMenuSignOutOnly: widget.accountMenuSignOutOnly,
                    ),
                    Expanded(child: widget.body),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SidebarContent extends StatelessWidget {
  const _SidebarContent({
    required this.navItems,
    required this.activeId,
    required this.collapsed,
    required this.showCollapseButton,
    required this.isDrawer,
    required this.roleLabel,
    required this.logoutLabel,
    required this.onToggleCollapse,
    required this.onCloseDrawer,
    required this.onSelectItem,
    required this.onLogout,
  });

  final List<PortalNavItem> navItems;
  final String activeId;
  final bool collapsed;
  final bool showCollapseButton;
  final bool isDrawer;
  final String? roleLabel;
  final String logoutLabel;
  final VoidCallback onToggleCollapse;
  final VoidCallback onCloseDrawer;
  final ValueChanged<String> onSelectItem;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final borderColor = context.appBorder;
    return Column(
      children: [
        // Brand Header with visible collapse / expand arrow
        Container(
          height: 68,
          padding: EdgeInsets.symmetric(horizontal: collapsed ? 8 : 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: borderColor, width: 1)),
          ),
          child: collapsed
              ? Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: IconButton(
                          key: const Key('portal_sidebar_expand_button'),
                          tooltip: 'Expand sidebar',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          onPressed: onToggleCollapse,
                          icon: Icon(
                            Icons.chevron_right_rounded,
                            color: context.appTextPrimary,
                            size: 24,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Row(
                  children: [
                    const Expanded(child: IntelliCareerLogo(compact: true)),
                    if (showCollapseButton)
                      IconButton(
                        key: const Key('portal_sidebar_collapse_button'),
                        tooltip: 'Collapse sidebar',
                        onPressed: onToggleCollapse,
                        icon: Icon(
                          Icons.chevron_left_rounded,
                          color: context.appTextSecondary,
                          size: 22,
                        ),
                      )
                    else if (isDrawer)
                      IconButton(
                        tooltip: 'Close menu',
                        onPressed: onCloseDrawer,
                        icon: Icon(
                          Icons.close_rounded,
                          color: context.appTextSecondary,
                          size: 22,
                        ),
                      ),
                  ],
                ),
        ),

        if (!collapsed && roleLabel != null && roleLabel!.trim().isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: context.appMutedSurface,
              border: Border(bottom: BorderSide(color: borderColor, width: 1)),
            ),
            child: Text(
              roleLabel!.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.appTextSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
          ),

        // Scrollable Role-Specific Navigation Items
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            children: [
              for (final item in navItems)
                _SidebarNavTile(
                  key: item.itemKey,
                  icon: item.icon,
                  label: item.navLabel,
                  selected: activeId == item.id,
                  collapsed: collapsed,
                  onTap: () => onSelectItem(item.id),
                ),
            ],
          ),
        ),

        // Sign Out Footer
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: borderColor, width: 1)),
          ),
          child: _SidebarNavTile(
            key: const Key('dashboard_sign_out_button'),
            icon: Icons.logout_rounded,
            label: logoutLabel,
            selected: false,
            collapsed: collapsed,
            isDestructive: true,
            onTap: onLogout,
          ),
        ),
      ],
    );
  }
}

class _SidebarNavTile extends StatelessWidget {
  const _SidebarNavTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final activeBg = context.isDarkMode
        ? AppColors.brightCyanBlue
        : AppColors.darkNavyBlue;
    final fgColor = isDestructive
        ? AppColors.errorRed
        : selected
        ? AppColors.white
        : context.appTextPrimary;
    final iconColor = isDestructive
        ? AppColors.errorRed
        : selected
        ? AppColors.white
        : context.appTextSecondary;

    final tile = Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: EdgeInsets.symmetric(
        horizontal: collapsed ? 0 : 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: selected ? activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: collapsed
          ? Center(child: Icon(icon, size: 20, color: iconColor))
          : Row(
              children: [
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fgColor,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
    );

    final ink = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: tile,
    );

    return collapsed ? Tooltip(message: label, child: ink) : ink;
  }
}

class _PortalTopBar extends StatelessWidget {
  const _PortalTopBar({
    required this.title,
    required this.titleKey,
    required this.user,
    required this.displayName,
    required this.roleLabel,
    required this.isDesktop,
    required this.isCompactMobile,
    required this.showBackButton,
    required this.onBack,
    required this.onOpenDrawer,
    required this.onOpenNotifications,
    required this.onOpenProfile,
    required this.onOpenSettings,
    required this.headerActions,
    required this.onLogout,
    required this.accountMenuSignOutOnly,
  });

  final String title;
  final Key? titleKey;
  final UserProfile user;
  final String? displayName;
  final String? roleLabel;
  final bool isDesktop;
  final bool isCompactMobile;
  final bool showBackButton;
  final VoidCallback? onBack;
  final VoidCallback onOpenDrawer;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenSettings;
  final List<Widget> headerActions;
  final VoidCallback onLogout;
  final bool accountMenuSignOutOnly;

  @override
  Widget build(BuildContext context) {
    final resolvedName = (displayName != null && displayName!.trim().isNotEmpty)
        ? displayName!.trim()
        : user.name;
    final initials = resolvedName.isNotEmpty
        ? resolvedName
              .split(RegExp(r'\s+'))
              .where((e) => e.isNotEmpty)
              .take(2)
              .map((e) => e[0])
              .join()
              .toUpperCase()
        : 'U';

    return Container(
      height: 68,
      padding: EdgeInsets.symmetric(horizontal: isCompactMobile ? 10 : 18),
      decoration: BoxDecoration(
        color: context.appSurface,
        border: Border(bottom: BorderSide(color: context.appBorder, width: 1)),
      ),
      child: Row(
        children: [
          if (!isDesktop)
            IconButton(
              key: const Key('portal_mobile_menu_button'),
              tooltip: 'Open menu',
              onPressed: onOpenDrawer,
              icon: Icon(Icons.menu_rounded, color: context.appTextPrimary),
            ),
          if (showBackButton)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton(
                key: const Key('portal_back_button'),
                tooltip: 'Back',
                onPressed: onBack,
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: context.appTextPrimary,
                ),
              ),
            ),
          Expanded(
            child: Text(
              title,
              key: titleKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.appTextPrimary,
                fontSize: isCompactMobile ? 15.5 : 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ...headerActions,
          if (onOpenNotifications != null)
            IconButton(
              tooltip: 'Notifications',
              onPressed: onOpenNotifications,
              icon: Icon(
                Icons.notifications_none_rounded,
                color: context.appTextPrimary,
              ),
            ),
          if (!isCompactMobile) const SizedBox(width: 4),
          PopupMenuButton<String>(
            key: const Key('portal_account_dropdown_button'),
            tooltip: 'Account menu',
            offset: const Offset(0, 48),
            onSelected: (value) {
              if (!accountMenuSignOutOnly && value == 'profile') {
                onOpenProfile?.call();
              } else if (!accountMenuSignOutOnly && value == 'settings') {
                onOpenSettings?.call();
              } else if (value == 'logout') {
                onLogout();
              }
            },
            itemBuilder: (context) => [
              if (!accountMenuSignOutOnly) ...[
                PopupMenuItem<String>(
                  key: const Key('account_menu_my_profile'),
                  value: 'profile',
                  child: Row(
                    children: [
                      Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                        color: context.appTextPrimary,
                      ),
                      const SizedBox(width: 10),
                      const Text('My Profile'),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  key: const Key('account_menu_settings'),
                  value: 'settings',
                  child: Row(
                    children: [
                      Icon(
                        Icons.settings_outlined,
                        size: 18,
                        color: context.appTextPrimary,
                      ),
                      const SizedBox(width: 10),
                      const Text('Settings'),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
              ],
              const PopupMenuItem<String>(
                key: Key('account_menu_sign_out'),
                value: 'logout',
                child: Row(
                  children: [
                    Icon(
                      Icons.logout_rounded,
                      size: 18,
                      color: AppColors.errorRed,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Sign Out',
                      style: TextStyle(color: AppColors.errorRed),
                    ),
                  ],
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: context.isDarkMode
                        ? AppColors.brightCyanBlue
                        : AppColors.darkNavyBlue,
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (isDesktop) ...[
                    const SizedBox(width: 9),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            resolvedName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.appTextPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (roleLabel != null && roleLabel!.isNotEmpty)
                            Text(
                              roleLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.appTextSecondary,
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: context.appTextSecondary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
