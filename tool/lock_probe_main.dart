// Prov på grenen prov/skarmlas-borttaget. Ska inte mergas.
// Skriver bara fasta koder till loggen, aldrig nycklar.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/main.dart' as app;

const _files = '/data/data/io.github.w1sam1one.sha/files';

// ignore: avoid_print
void _say(String text) => print('LOCKPROBE $text');

Future<void> _step(String name, Future<String> Function() run) async {
  try {
    _say('$name: ${await run()}');
  } on CryptoException catch (e) {
    _say('$name: FEL ${e.kind.name}');
  } catch (e) {
    _say('$name: FEL ${e.runtimeType}');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final phaseFile = File('$_files/probe_phase');
  final phase = phaseFile.existsSync()
      ? phaseFile.readAsStringSync().trim()
      : 'none';
  final crypto = ShaCryptoService(vault: AndroidKeystoreVault());
  _say('start $phase');
  await _step('skydd', () async {
    final p = await crypto.keyProtection();
    return 'level=${p.level.name} deviceSecure=${p.deviceSecure}';
  });
  if (phase.startsWith('load')) {
    await _step('ladda', () async {
      final identity = await crypto.loadIdentity();
      if (identity == null) return 'INGEN IDENTITET';
      await crypto.olm.checkSaved();
      return 'IDENTITETEN FINNS';
    });
  }
  if (phase.startsWith('reset')) {
    await _step('radera', () async {
      await crypto.resetIdentity();
      return 'ok';
    });
  }
  if (phase.startsWith('reset') || phase.startsWith('create')) {
    await _step('skapa', () async {
      await crypto.createIdentity();
      return 'SKAPAD';
    });
  }
  _say('slut $phase');
  // Sedan den riktiga appen, så att skärmen går att läsa av.
  app.main();
}
