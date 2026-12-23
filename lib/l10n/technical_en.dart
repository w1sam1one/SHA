import 'technical_info.dart';

/// "Teknisk information" in English: the same statements as in
/// `technical_sv.dart`, one for one. The user sees "the server", never
/// "the relay" (0004 §10).
const technicalEn = TechnicalInfo(
  before: [
    TechnicalSection(
      title: 'Identity',
      lines: [
        'The app has two key pairs: an Olm account for the messages and '
            'an X25519 key pair for the mailboxes of contacts from an older '
            'version of the app. What is shown as your '
            'identity is SHA-256 of the public X25519 key.',
        'What is saved is encrypted with AES-256-GCM by a key in Android '
            'Keystore – in StrongBox if the phone has it, otherwise in the '
            'TEE if there is one. If both are missing the key is protected '
            'by software only, and the app then warns you. The Keystore key '
            'cannot be exported and only works while the phone is unlocked.',
        'The X25519 key pair is created from two random sources, Dart and '
            'Android, mixed with HKDF-SHA256. The keys of the Olm account '
            'are created by the Olm library (vodozemac).',
      ],
    ),
    TechnicalSection(
      title: 'Contacts',
      lines: [
        'A contact is only added by scanning each other\'s QR codes. Do '
            'it when you meet in person. The code holds the Olm identity '
            'key, a new one-time key and a secret of 32 random bytes that '
            'is only for that meeting. The code is therefore secret: show '
            'it only to the person you meet.',
        'The verification code is 20 digits worked out with SHA-256 from '
            'your two codes: the keys and a fingerprint of the secrets.',
        'From the two secrets, keys are worked out with HKDF-SHA256. They '
            'are used for an extra lock with AES-256-GCM outside Olm, and '
            'for the mailbox IDs. The lock is used from when both have '
            'scanned and the phones have seen it work. After a meeting the '
            'app therefore sends an empty packet to the contact within '
            'about an hour, and then once a day until it has worked. No '
            'cryptography expert has reviewed this layer yet.',
        'Contacts added in an older version of the app have only Olm '
            'until you meet and scan each other again.',
        'Under Settings › About you, you can choose a name and a picture '
            'of your own. The picture is remade on the phone to 256 × 256 '
            'pixels, without the other details of the picture file. The '
            'name and the picture are sent as an encrypted message to '
            'each contact, at a random time of its own within about an '
            'hour while the app is open, and to a new contact after you '
            'have met. The server then sees one packet to each contact, '
            'but not what is in it. '
            'A contact\'s own name and picture are shown only in the '
            'contact view and have not been checked.',
      ],
    ),
    TechnicalSection(
      title: 'Messages',
      lines: [
        'Messages are encrypted with Olm (vodozemac), the same protocol '
            'that Matrix uses. Every message gets a new key.',
        'Every message is padded to one of five fixed sizes before it is '
            'encrypted.',
        'The account, the sessions and the contacts are saved in a single '
            'entry that is encrypted with a key in Android Keystore. A '
            'message stays there until it has been sent or shown.',
        'The history is saved in entries of its own, encrypted with the '
            'same key, for as long as you have chosen under Settings. Then '
            'it is removed from the app. If you choose "Forever" it stays '
            'until you delete it yourself under Settings › Chats. Copies '
            'may remain in the phone\'s storage until you uninstall the '
            'app. If you choose "Do not keep", no shown message is saved. A '
            'message that has not been shown or sent yet is kept encrypted '
            'in the app\'s storage until it has, and what has been shown '
            'stays in working memory until the app is closed.',
      ],
    ),
    TechnicalSection(
      title: 'The server',
      lines: [
        'Messages go through a server that you set. The server only takes '
            'in and hands out packets. It has no accounts and sends no '
            'notifications.',
        'A packet is addressed to a mailbox ID that changes every day and '
            'differs per contact and direction. The server sees the mailbox '
            'ID, the size of the packet, when the packet arrived, when you '
            'fetch and your IP address. Mailboxes fetched from the same IP '
            'address at about the same time can be linked together. With '
            'the choice "Instantly" all your mailboxes are fetched in one '
            'request, and the server sees that they belong together even '
            'if the IP address changes.',
        'In the first messages to a contact, and after every new scan, '
            'until the contact has answered, your Olm identity key is in '
            'the Olm message (that is how Olm works). When the extra lock '
            'is used, the key is inside the lock and the server does not '
            'see it. Without it, the key stands unencrypted in the packet. '
            'The server can then see that the packets come from the same '
            'person and belong to the same conversation, also in different '
            'mailboxes, on different days and from different IP addresses. '
            'The key is not your name, but it is in your QR code. If the '
            'server has seen both QR codes, yours and your contact\'s, it '
            'can see who writes to whom.',
        'SHA\'s server program does not store your IP address on disk or '
            'in logs. For the spam limit it is kept in the server\'s memory '
            'for as long as requests come from it, also from others on the '
            'same network, and is removed at most 90 seconds after the last '
            'one. Whoever runs the server, and whoever rents it out, can '
            'still see and save the traffic.',
        'We recommend a VPN if you do not want the server to see your IP '
            'address.',
        'With the choice "Use Tor (requires Orbot)" the app connects '
            'only to Orbot\'s port on the phone, and never directly to '
            'the server. The app cannot check that it is Orbot '
            'that answers on the phone. You can also use Orbot\'s VPN mode '
            'instead of this choice; then you cannot use another VPN app '
            'at the same time.',
        'With the choice "In the background too" (Settings › Fetching, '
            'off from the start) the app asks the server every so often '
            'whether something has come, also when it is closed, and '
            'shows the notification "New message". Nothing is fetched or '
            'decrypted then. So that the question can be asked while the '
            'phone is locked, the mailbox ids for the next days and the '
            'server\'s address are kept outside the app\'s encrypted '
            'storage. The server sees the questions around the clock and '
            'can work out which mailboxes belong together. This part has '
            'not been reviewed by a cryptography expert.',
        'The app only fetches while it is open. With the choice '
            '"Instantly" a request waits at the server for as long as the '
            'app is open. With the other choices the app fetches once '
            'within a few seconds when you open it, and then each mailbox '
            'at a random time of its own in every round. A round is the '
            'interval you have chosen, or longer if you have many '
            'contacts.',
      ],
    ),
  ],
  after: [
    TechnicalSection(
      title: 'The app lock',
      lines: [
        'The app locks when it is opened and when it has been in the '
            'background for as long as you have chosen under Settings › '
            'Privacy, 5 minutes unless you change it. What was open is '
            'then closed. You unlock with the phone\'s own lock, for example '
            'fingerprint, PIN or pattern. If the phone has no screen lock '
            'the app is not locked.',
        'The lock hides the screen. The key in Android Keystore does not '
            'yet require that you have unlocked the app.',
      ],
    ),
    TechnicalSection(
      title: 'Not there yet',
      lines: [
        'No backup. If you lose the phone you have to meet and scan each '
            'other\'s QR codes again.',
      ],
    ),
  ],
  signatureTitle: 'The app\'s signature',
  signatureIntro:
      'The fingerprint of the certificate the app is signed with (SHA-256):',
  signatureNotProof:
      'Compare it with the fingerprint on the website and in the README. A '
      'fake app can show any value here, so it does not replace the check '
      'with apksigner or a verification tool before you install the app or '
      'a new version. How to do it is on the website.',
  signatureDebug:
      'This is a development version. It is signed with a key for '
      'development, so the fingerprint is not the one on the website.',
  signatureUnreadable: 'The fingerprint could not be read.',
  signatureReading: 'Reading the fingerprint …',
);
