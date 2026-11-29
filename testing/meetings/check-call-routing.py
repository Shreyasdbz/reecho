"""Check which of three known test signals reached a 16 kHz mono PCM16 meeting recording."""
import math
import statistics
import struct
import sys
import wave


def measure(path):
    tones = (431, 733, 1597)
    rate = 16_000
    kernels = {hz: [(math.cos(i * 2 * math.pi * hz / rate), math.sin(i * 2 * math.pi * hz / rate))
                    for i in range(rate)] for hz in tones}
    levels = {hz: [] for hz in tones}
    with wave.open(path) as audio:
        if (audio.getframerate(), audio.getnchannels(), audio.getsampwidth()) != (rate, 1, 2):
            raise ValueError("Convert the recording to mono PCM16 WAV at 16000 Hz.")
        audio.readframes(rate)  # Ignore warm-up in the first second.
        while len(raw := audio.readframes(rate)) == rate * 2:
            samples = struct.unpack(f"<{rate}h", raw)
            for hz, kernel in kernels.items():
                real = sum(v * k[0] for v, k in zip(samples, kernel))
                imag = sum(v * k[1] for v, k in zip(samples, kernel))
                levels[hz].append(2 * math.hypot(real, imag) / (rate * 32768))
    if not levels[431]:
        raise ValueError("Record at least two full seconds.")
    return [statistics.median(levels[hz]) for hz in tones]


if __name__ == "__main__":
    mic, call, other = measure(sys.argv[1])
    print(f"Microphone {mic:.8f}, call app {call:.8f}, other app {other:.8f}")
    quieter = min(mic, call)
    if quieter <= 0.01 or other >= quieter / 100:
        sys.exit("Expected both sources and at least 40 dB isolation from the unrelated app.")
