import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalStorage {
  static const _keyThemeMode = 'loanowner.themeMode';
  static const _keyAuthToken = 'loanowner.authToken';
  static const _keyDemoSnapshot = 'loanowner.demoSnapshot';
  static const _keyDemoAuth = 'loanowner.demoAuthenticated';

  Future<ThemeMode?> loadThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyThemeMode);
      if (raw == 'dark') return ThemeMode.dark;
      if (raw == 'light') return ThemeMode.light;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyThemeMode, mode == ThemeMode.dark ? 'dark' : 'light');
    } catch (_) {}
  }

  Future<String?> loadAuthToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_keyAuthToken);
      return (token != null && token.isNotEmpty) ? token : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveAuthToken(String? token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (token == null || token.isEmpty) {
        await prefs.remove(_keyAuthToken);
      } else {
        await prefs.setString(_keyAuthToken, token);
      }
    } catch (_) {}
  }

  Future<bool> loadDemoAuthenticated() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_keyDemoAuth) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveDemoAuthenticated(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyDemoAuth, value);
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> loadDemoSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyDemoSnapshot);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDemoSnapshot(Map<String, dynamic> snapshot) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyDemoSnapshot, jsonEncode(snapshot));
    } catch (_) {}
  }
}
