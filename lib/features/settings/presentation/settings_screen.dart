import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/preferences/date_format_preferences.dart';
import '../../../core/preferences/app_theme_preferences.dart';
import '../../../core/preferences/app_language_preferences.dart';
import '../../../core/localization/app_strings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _pattern = DateFormatPreferences.defaultPattern;
  String _languageCode = 'en';
  String _themeMode = 'system';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pattern = await DateFormatPreferences.load();
      final locale = await AppLanguagePreferences.load();
      final themeMode = await AppThemePreferences.load();
      if (mounted)
        setState(() {
          _pattern = pattern;
          _languageCode = locale.languageCode;
          _themeMode = AppThemePreferences.valueOf(themeMode);
          _loading = false;
        });
    } catch (error) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = error.toString();
        });
    }
  }

  Future<void> _selectLanguage(String? value) async {
    if (value == null || value == _languageCode) return;
    setState(() {
      _languageCode = value;
      _saving = true;
      _error = null;
    });
    try {
      await AppLanguagePreferences.save(value);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _selectTheme(String? value) async {
    if (value == null || value == _themeMode) return;
    setState(() {
      _themeMode = value;
      _saving = true;
      _error = null;
    });
    try {
      await AppThemePreferences.save(value);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _select(String? value) async {
    if (value == null || value == _pattern) return;
    setState(() {
      _pattern = value;
      _saving = true;
      _error = null;
    });
    try {
      await DateFormatPreferences.save(value);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sample = DateTime(2026, 12, 4);
    final tr = context.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Settings'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(tr('Bank SMS import'),
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.sms_outlined),
              title: Text(tr('Import transaction from SMS')),
              subtitle: Text(tr(
                  'Paste a bank SMS and review the detected transaction. No inbox permission is needed.')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/transactions/import-sms'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.file_upload_outlined),
              title: Text(tr('Import TrackWallet CSV')),
              subtitle: Text(
                  tr('Preview and import transactions from a CSV export.')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/transactions/import-trackwallet'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(tr('Preview TrackWallet PDF text')),
              subtitle: Text(tr('Extract selectable text for format review')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/transactions/import-trackwallet-pdf'),
            ),
          ),
          const SizedBox(height: 24),
          Text(tr('Language'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(tr(
              'Language applies across the app and is saved on this device.')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _languageCode,
            decoration: InputDecoration(labelText: tr('Choose app language')),
            items: [
              DropdownMenuItem(value: 'en', child: Text(tr('English'))),
              DropdownMenuItem(value: 'gu', child: Text(tr('Gujarati'))),
              DropdownMenuItem(value: 'hi', child: Text(tr('Hindi'))),
            ],
            onChanged: _saving ? null : _selectLanguage,
          ),
          const SizedBox(height: 24),
          Text(tr('Appearance'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(tr(
              'Choose System, Light or Dark appearance. This preference is saved on this device and is independent of the selected finance profile.')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _themeMode,
            decoration: InputDecoration(labelText: tr('App theme')),
            items: [
              DropdownMenuItem(value: 'system', child: Text(tr('System'))),
              DropdownMenuItem(value: 'light', child: Text(tr('Light'))),
              DropdownMenuItem(value: 'dark', child: Text(tr('Dark'))),
            ],
            onChanged: _saving ? null : _selectTheme,
          ),
          const SizedBox(height: 24),
          Text(tr('Date format'),
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(tr(
              'Choose how dates appear in the app. This preference is stored on this device and is independent of the selected finance profile.')),
          const SizedBox(height: 16),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else
            DropdownButtonFormField<String>(
              value: _pattern,
              decoration: InputDecoration(labelText: tr('Display format')),
              items: const [
                DropdownMenuItem(
                    value: 'dd/MM/yyyy', child: Text('DD/MM/YYYY')),
                DropdownMenuItem(
                    value: 'MM/dd/yyyy', child: Text('MM/DD/YYYY')),
                DropdownMenuItem(
                    value: 'yyyy-MM-dd', child: Text('YYYY-MM-DD')),
              ],
              onChanged: _saving ? null : _select,
            ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              title: Text(tr('Live preview')),
              subtitle: Text(DateFormatPreferences.format(sample, _pattern),
                  style: Theme.of(context).textTheme.headlineSmall),
              trailing: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    );
  }
}
