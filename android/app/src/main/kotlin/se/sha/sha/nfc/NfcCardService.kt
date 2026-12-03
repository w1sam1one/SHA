package se.sha.sha.nfc

import android.nfc.cardemulation.HostApduService
import android.os.Bundle

/**
 * This phone as a card at the meeting (HCE, 0026). OGRANSKAT (0026).
 *
 * Disabled in the manifest. [NfcChannel] enables it only while the meeting
 * page has NFC on, and `requireDeviceUnlock` in `res/xml/nfc_card_service.xml`
 * keeps it from answering on a locked phone. It only carries bytes: every
 * command goes to the app ([NfcChannel.onCommand]), which answers. With no
 * meeting in memory, for example after a crash, it answers "not here".
 */
class NfcCardService : HostApduService() {
    companion object {
        /** "Not here" (6A82): no meeting is open. */
        val NOT_ACTIVE = byteArrayOf(0x6A, 0x82.toByte())
    }

    override fun processCommandApdu(commandApdu: ByteArray, extras: Bundle?): ByteArray? {
        val meeting = NfcChannel.active
        if (meeting == null) {
            // Left on, for example by a crash: off now.
            NfcChannel.disableService(applicationContext)
            return NOT_ACTIVE
        }
        // Answered later with sendResponseApdu, when the app has answered.
        meeting.onCommand(commandApdu, this)
        return null
    }

    override fun onDeactivated(reason: Int) {
        NfcChannel.active?.onCardLost()
    }
}
