import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../utils/constants.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isAdminUser = false;   // true if this account HAS the admin role
  bool _isAdminMode = false;   // true if currently viewing the admin dashboard
  bool _loadingRole = true;

  @override
  void initState() {
    super.initState();
    _loadRoleAndMode();
  }

  Future<void> _loadRoleAndMode() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString('user');
    String role = 'user';
    if (userStr != null) {
      try {
        role = jsonDecode(userStr)['role'] ?? 'user';
      } catch (_) {}
    }
    final viewMode = await ApiService.getViewMode();

    if (mounted) {
      setState(() {
        _isAdminUser = role == 'admin';
        _isAdminMode = viewMode == 'admin';
        _loadingRole = false;
      });
    }
  }

  // ✅ Flips the local view-mode flag only — no logout, no new token,
  // no separate admin login. The same account just switches which
  // dashboard it's currently looking at.
  Future<void> _toggleAdminMode() async {
    final newMode = _isAdminMode ? 'user' : 'admin';
    await ApiService.setViewMode(newMode);
    if (!mounted) return;

    if (newMode == 'admin') {
      Navigator.pushNamedAndRemoveUntil(context, '/admin_dashboard', (route) => false);
    } else {
      Navigator.pushNamedAndRemoveUntil(context, '/dashboard', (route) => false);
    }
  }

  Future<void> _handleLogout(BuildContext context) async {
    // Show confirmation dialog
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ApiService.clearToken();
      if (context.mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        children: [
          const SizedBox(height: 20),
          _buildSectionHeader('Account'),
          _buildSettingTile(
            icon: Icons.person_outline,
            title: 'Profile Details',
            onTap: () {},
          ),
          _buildSettingTile(
            icon: Icons.notifications_none,
            title: 'Notifications',
            onTap: () {},
          ),
          // ✅ Admin Panel / Switch to User — only visible for accounts
          // that actually have the admin role (granted via pgAdmin).
          if (!_loadingRole && _isAdminUser)
            _buildSettingTile(
              icon: _isAdminMode ? Icons.switch_account_outlined : Icons.admin_panel_settings_outlined,
              title: _isAdminMode ? 'Switch to User' : 'Admin Panel',
              titleColor: const Color(0xFF2D6A4F),
              onTap: _toggleAdminMode,
            ),
          const Divider(),
          _buildSectionHeader('General'),
          _buildSettingTile(
            icon: Icons.language,
            title: 'Language',
            trailing: const Text('English', style: TextStyle(color: Colors.grey)),
            onTap: () {},
          ),
          _buildSettingTile(
            icon: Icons.security,
            title: 'Privacy & Security',
            onTap: () {},
          ),
          const Divider(),
          _buildSectionHeader('Support'),
          _buildSettingTile(
            icon: Icons.help_outline,
            title: 'Help Center',
            onTap: () {},
          ),
          _buildSettingTile(
            icon: Icons.info_outline,
            title: 'About App',
            onTap: () {},
          ),
          const SizedBox(height: 30),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: ElevatedButton.icon(
              onPressed: () => _handleLogout(context),
              icon: const Icon(Icons.logout, color: Colors.white),
              label: const Text('Log Out', style: TextStyle(color: Colors.white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              'Version 1.0.0',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 5),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: AppColors.primary,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required String title,
    Widget? trailing,
    Color? titleColor,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: titleColor ?? AppColors.primary),
      title: Text(title, style: titleColor != null ? TextStyle(color: titleColor, fontWeight: FontWeight.w600) : null),
      trailing: trailing ?? const Icon(Icons.chevron_right, color: Colors.grey),
      onTap: onTap,
    );
  }
}
