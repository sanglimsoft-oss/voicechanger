package app.voicechanger

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "voicechanger/audio")
            .setMethodCallHandler { call, result ->
                val input = call.argument<String>("input")!!
                val output = call.argument<String>("output")!!
                thread {
                    try {
                        val answer: Any? = when (call.method) {
                            "decode" -> AudioCodec.decode(input, output, call.argument("maxSeconds")!!)
                            "encode" -> AudioCodec.encode(input, output).let { null }
                            else -> throw UnsupportedOperationException(call.method)
                        }
                        runOnUiThread { result.success(answer) }
                    } catch (e: Exception) {
                        File(output).delete()
                        runOnUiThread { result.error("audio", e.message, null) }
                    }
                }
            }
    }
}

/** Decodes audio files to mono 16-bit WAV and encodes WAV as m4a. */
object AudioCodec {
    private const val TIMEOUT = 10_000L

    /** Returns true if the input was longer than [maxSeconds]. */
    fun decode(input: String, output: String, maxSeconds: Int): Boolean {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(input)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)!!.startsWith("audio/")
            }
            extractor.selectTrack(track)
            var format = extractor.getTrackFormat(track)
            val mime = format.getString(MediaFormat.KEY_MIME)!!
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var sourceRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var float = false
            // WAV input is already PCM; there is no decoder to run it through.
            val raw = mime == "audio/raw"
            fun readLayout(f: MediaFormat) {
                channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                sourceRate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                if (f.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                    val encoding = f.getInteger(MediaFormat.KEY_PCM_ENCODING)
                    require(encoding == AudioFormat.ENCODING_PCM_16BIT || encoding == AudioFormat.ENCODING_PCM_FLOAT)
                    float = encoding == AudioFormat.ENCODING_PCM_FLOAT
                }
            }
            readLayout(format)

            RandomAccessFile(output, "rw").use { file ->
                file.setLength(0)
                file.write(ByteArray(44))
                var written = 0L
                var sum = 0f
                var count = 0
                var cut = false

                // AAC takes at most 48 kHz, so higher rates are averaged down.
                fun write(data: ByteBuffer) {
                    data.order(ByteOrder.LITTLE_ENDIAN)
                    val step = maxOf(1, (sourceRate + 47999) / 48000)
                    val limit = maxSeconds.toLong() * (sourceRate / step)
                    val width = (if (float) 4 else 2) * channels
                    val out = ByteBuffer.allocate(data.remaining() / width * 2 + 2)
                        .order(ByteOrder.LITTLE_ENDIAN)
                    while (data.remaining() >= width) {
                        if (written >= limit) {
                            cut = true
                            break
                        }
                        repeat(channels) { sum += if (float) data.float else data.short / 32768f }
                        if (++count < step) continue
                        out.putShort((sum / (channels * step) * 32767).coerceIn(-32768f, 32767f).toInt().toShort())
                        sum = 0f
                        count = 0
                        written++
                    }
                    file.write(out.array(), 0, out.position())
                }

                if (raw) {
                    val buffer = ByteBuffer.allocate(1 shl 18)
                    while (!cut) {
                        buffer.clear()
                        val size = extractor.readSampleData(buffer, 0)
                        if (size < 0) break
                        buffer.position(0)
                        buffer.limit(size)
                        write(buffer)
                        extractor.advance()
                    }
                } else {
                    val decoder = MediaCodec.createDecoderByType(mime).also { codec = it }
                    decoder.configure(format, null, null, 0)
                    decoder.start()
                    val info = MediaCodec.BufferInfo()
                    var inputDone = false
                    var idle = 0
                    while (!cut) {
                        if (!inputDone) {
                            val i = decoder.dequeueInputBuffer(TIMEOUT)
                            if (i >= 0) {
                                val size = extractor.readSampleData(decoder.getInputBuffer(i)!!, 0)
                                if (size < 0) {
                                    decoder.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                    inputDone = true
                                } else {
                                    decoder.queueInputBuffer(i, 0, size, extractor.sampleTime, 0)
                                    extractor.advance()
                                }
                            }
                        }
                        val o = decoder.dequeueOutputBuffer(info, TIMEOUT)
                        if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                            format = decoder.outputFormat
                            readLayout(format)
                        } else if (o >= 0) {
                            idle = 0
                            val data = decoder.getOutputBuffer(o)!!
                            data.position(info.offset)
                            data.limit(info.offset + info.size)
                            write(data)
                            decoder.releaseOutputBuffer(o, false)
                            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                        } else {
                            check(++idle < 500) { "decoder stalled" }
                        }
                    }
                }
                val rate = sourceRate / maxOf(1, (sourceRate + 47999) / 48000)
                file.seek(0)
                file.write(header((written * 2).toInt(), rate))
                return cut
            }
        } finally {
            codec?.release()
            extractor.release()
        }
    }

    private fun header(size: Int, rate: Int): ByteArray =
        ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
            .put("RIFF".toByteArray()).putInt(36 + size)
            .put("WAVEfmt ".toByteArray()).putInt(16)
            .putShort(1).putShort(1).putInt(rate).putInt(rate * 2)
            .putShort(2).putShort(16)
            .put("data".toByteArray()).putInt(size)
            .array()

    /** [input] is a mono 16-bit WAV with a 44 byte header. */
    fun encode(input: String, output: String) {
        RandomAccessFile(input, "r").use { file ->
            file.seek(24)
            val rate = Integer.reverseBytes(file.readInt())
            file.seek(44)
            val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, 1)
            format.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            format.setInteger(MediaFormat.KEY_BIT_RATE, if (rate >= 32000) 96000 else 32000)
            format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
            val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
            val muxer = MediaMuxer(output, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var track = -1
            try {
                codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                codec.start()
                val info = MediaCodec.BufferInfo()
                val chunk = ByteArray(8192)
                var frames = 0L
                var inputDone = false
                var idle = 0
                while (true) {
                    if (!inputDone) {
                        val i = codec.dequeueInputBuffer(TIMEOUT)
                        if (i >= 0) {
                            val buffer = codec.getInputBuffer(i)!!
                            val size = file.read(chunk, 0, minOf(chunk.size, buffer.capacity()) and 1.inv())
                            val time = frames * 1_000_000 / rate
                            if (size <= 0) {
                                codec.queueInputBuffer(i, 0, 0, time, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                buffer.put(chunk, 0, size)
                                codec.queueInputBuffer(i, 0, size, time, 0)
                                frames += size / 2
                            }
                        }
                    }
                    val o = codec.dequeueOutputBuffer(info, TIMEOUT)
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        track = muxer.addTrack(codec.outputFormat)
                        muxer.start()
                    } else if (o >= 0) {
                        idle = 0
                        val config = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                        if (!config && info.size > 0) {
                            muxer.writeSampleData(track, codec.getOutputBuffer(o)!!, info)
                        }
                        codec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    } else {
                        check(++idle < 500) { "encoder stalled" }
                    }
                }
                muxer.stop()
            } finally {
                codec.release()
                muxer.release()
            }
        }
    }
}
