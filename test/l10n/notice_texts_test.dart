// 0004 §10: every row gives the approved text.
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/l10n/texts_en.dart';
import 'package:sha/l10n/texts_sv.dart';

void main() {
  const sv = SvTexts();
  const again =
      'Händer det igen, träffas och skanna varandras QR-koder på '
      'nytt.';

  test('nothing to show', () {
    expect(sv.failureNotices('Jonas', const OlmFailureCounts()), isEmpty);
  });

  test('"kunde inte läsas" with one and with several messages', () {
    expect(sv.failureNotices('Jonas', const OlmFailureCounts(unreadable: 1)), [
      'Ett meddelande från Jonas kunde inte läsas. $again',
    ]);
    expect(sv.failureNotices('Jonas', const OlmFailureCounts(unreadable: 3)), [
      '3 meddelanden från Jonas kunde inte läsas. $again',
    ]);
  });

  test('too late, and a gap that is too big', () {
    expect(sv.failureNotices('Jonas', const OlmFailureCounts(tooLate: 2)), [
      'Ett äldre meddelande från Jonas kom fram för sent och kan inte läsas.',
    ]);
    expect(sv.failureNotices('Jonas', const OlmFailureCounts(gapTooBig: 1)), [
      'Några meddelanden från Jonas saknas. Be Jonas skriva igen.',
    ]);
  });

  test('malformed packets show nothing', () {
    expect(
      sv.failureNotices('Jonas', const OlmFailureCounts(malformed: 9)),
      isEmpty,
    );
  });

  test('the texts about pictures, in the words of 0017', () {
    expect(sv.sendImage, 'Skicka bild');
    expect(
      sv.sendImageText,
      'Appen gör om bilden innan den skickas. Den blir mindre, och '
      'platsuppgifter och annan information i bildfilen följer inte med.',
    );
    expect(sv.imageReceiving(1), 'Bilden tas emot …');
    expect(sv.imageReceiving(3), '3 bilder tas emot …');
    expect(
      sv.imageIncomplete('Jonas'),
      'En bild från Jonas kom inte fram helt.',
    );
    expect(sv.imageUnreadable('Jonas'), 'En bild från Jonas kunde inte visas.');
    expect(sv.imageLabel, 'Bild');
    expect(sv.imageGone, 'Bilden kan inte visas.');
  });

  test('the texts about voice messages, in the words of 0018', () {
    expect(
      sv.voiceExplain,
      'SHA behöver mikrofonen för att spela in röstmeddelanden. Den används '
      'bara medan du håller in knappen. Ljudet skickas och sparas bara '
      'krypterat.',
    );
    expect(
      sv.voiceDenied,
      'Mikrofonen är avstängd för SHA. Du kan ge behörighet i telefonens '
      'inställningar.',
    );
    expect(sv.voiceRecording('0:12'), 'Spelar in … 0:12');
    expect(sv.voiceDiscarded, 'Inspelningen avbröts och slängdes.');
    expect(sv.voiceReceiving(1), 'Röstmeddelandet tas emot …');
    expect(sv.voiceReceiving(3), '3 röstmeddelanden tas emot …');
    expect(
      sv.voiceIncomplete('Jonas'),
      'Ett röstmeddelande från Jonas kom inte fram helt.',
    );
    expect(
      sv.voiceUnreadable('Jonas'),
      'Ett röstmeddelande från Jonas kunde inte spelas upp.',
    );
    expect(sv.voiceLabel, 'Röstmeddelande');
    expect(sv.voiceGone, 'Röstmeddelandet kan inte spelas upp.');
  });

  test('the server texts', () {
    expect(
      sv.serverFull,
      'Meddelandet väntar. Servern har inte plats för det just nu. Appen '
      'försöker igen.',
    );
    expect(
      sv.serverBusy,
      'Servern är upptagen. Appen försöker igen om en stund.',
    );
  });

  test('the texts of Tor through Orbot (0019)', () {
    expect(
      sv.torNoOrbot,
      'Appen når inte Orbot. Starta Orbot, eller stäng av Tor under '
      'Inställningar.',
    );
    expect(sv.torHeading, 'Tor');
    expect(sv.torUse, 'Använd Tor (kräver Orbot)');
    expect(sv.torPort(8118), 'Orbots port: 8118');
    expect(sv.torPortChange, 'Ändra port');
    expect(sv.torPortTitle, 'Orbots port');
    expect(sv.torPortHint, 'Ett tal från 1 till 65535');
    expect(sv.torPortError, 'Skriv ett tal från 1 till 65535.');
    // The choice is named the same way where it is explained.
    expect(sv.technical.before.last.lines.join(' '), contains(sv.torUse));
    const en = EnTexts();
    expect(en.technical.before.last.lines.join(' '), contains(en.torUse));
  });
}
