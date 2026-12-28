//SPDX-License-Identifier: GPL-2.0
package me.phh.sip

import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.SocketException
import java.util.TreeMap
import kotlin.concurrent.thread

/**
 * Reorders incoming RTP audio and releases it by its timestamp, DELAY_MS behind arrival,
 * so network jitter does not reach the speaker. Ends when the socket is closed.
 */
class JitterBuffer(
    private val socket: DatagramSocket,
    private val audioPt: Int,
    private val clockRate: Int,
) {
    private companion object {
        const val DELAY_MS = 80L     // raise to 100-120 if audio still breaks up
        const val MAX_AHEAD_MS = 400L
        const val MAX_PACKETS = 15   // 300 ms backlog
        const val KEEP_PACKETS = 5   // left after trimming a backlog
    }

    private class Packet(val data: ByteArray, val ts: Long)

    private val lock = Object()
    private val queue = TreeMap<Long, Packet>()
    private var closed = false
    private var ssrc: Int? = null
    private var seq = 0L
    private var ts = 0L
    private var played = -1L
    private var base: Long? = null

    init {
        thread(name = "rtp-receive") {
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_URGENT_AUDIO)
            val buf = ByteArray(2048)
            val dgram = DatagramPacket(buf, buf.size)
            try {
                while (true) {
                    dgram.length = buf.size
                    socket.receive(dgram)
                    add(buf.copyOf(dgram.length))
                }
            } catch (e: Exception) {
                // socket closed: the call ended
            } finally {
                synchronized(lock) { closed = true; lock.notifyAll() }
            }
        }
    }

    private fun now() = System.nanoTime() / 1_000_000

    private fun int(p: ByteArray, at: Int) =
        (0..3).fold(0) { v, i -> (v shl 8) or (p[at + i].toInt() and 0xff) }

    private fun add(p: ByteArray) {
        if (p.size < 13 || (p[1].toInt() and 0x7f) != audioPt) return
        val newSeq = ((p[2].toInt() and 0xff) shl 8) or (p[3].toInt() and 0xff)
        val newTs = int(p, 4)
        val source = int(p, 8)
        synchronized(lock) {
            var step = (newSeq - seq.toInt()).toShort().toLong()
            if (source != ssrc || step < -100) {
                // new stream: start over
                ssrc = source
                queue.clear()
                base = null
                played = -1L
                seq = newSeq.toLong()
                ts = newTs.toLong() and 0xffffffffL
                step = 0
            }
            val s = seq + step
            val t = ts + (newTs - ts.toInt()) // signed difference survives wraparound
            if (s > seq) { seq = s; ts = t }
            if (s <= played) return // too late
            queue[s] = Packet(p, t)
            if (queue.size > MAX_PACKETS) {
                while (queue.size > KEEP_PACKETS) queue.pollFirstEntry()
                base = null
            }
            lock.notifyAll()
        }
    }

    /** Blocks until the next packet is due, like DatagramSocket.receive() */
    fun take(out: DatagramPacket) {
        synchronized(lock) {
            while (true) {
                if (closed) throw SocketException("RTP socket closed")
                val first = queue.firstEntry()
                if (first == null) {
                    lock.wait()
                    continue
                }
                val time = now()
                val offset = first.value.ts * 1000 / clockRate
                var due = (base ?: (time + DELAY_MS - offset).also { base = it }) + offset
                if (due - time > MAX_AHEAD_MS || time - due > DELAY_MS) {
                    base = time + DELAY_MS - offset
                    due = time + DELAY_MS
                }
                if (due > time) {
                    lock.wait(due - time)
                    continue
                }
                queue.pollFirstEntry()
                played = first.key
                val data = first.value.data
                System.arraycopy(data, 0, out.data, 0, data.size)
                out.length = data.size
                return
            }
        }
    }
}
