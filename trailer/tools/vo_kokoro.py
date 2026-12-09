import sys, soundfile as sf
from kokoro_onnx import Kokoro
k = Kokoro('/tmp/tts/kokoro-v1.0.onnx', '/tmp/tts/voices-v1.0.bin')
lines = {'1_iron': 'Iron is proud.', '2_rust': 'Rust, is patient.', '3_wins': 'Rust always wins.'}
for voice in ('bm_george', 'am_onyx'):
    for name, text in lines.items():
        s, sr = k.create(text, voice=voice, speed=0.8, lang='en-gb' if voice.startswith('b') else 'en-us')
        sf.write(f'/tmp/tts/out/{voice}_{name}.wav', s, sr)
        print(voice, name, round(len(s)/sr, 2), sr)
