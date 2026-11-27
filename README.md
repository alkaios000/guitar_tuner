# G-Tuner — Offline Guitar Tuner & Panduan Kunci Gitar

Aplikasi Android Flutter **100% offline** untuk menyetem gitar secara akurat dengan tampilan jarum analog putih–biru, filter DSP khusus suara gitar (tahan bising/suara non-gitar), serta panduan 46 kunci gitar lengkap dengan fitur arsip kunci yang sudah dipelajari.

## Fitur Utama

- **100% Offline**: Tidak memerlukan koneksi internet (manifest APK release hanya menggunakan `RECORD_AUDIO` dan `VIBRATE`, tanpa izin `INTERNET`).
- **Tuner Jarum Putih–Biru dengan Batas Zona Hijau Jelas**:
  - Skala `-50¢` s/d `+50¢` dengan zona hijau eksplisit (`-5¢` s/d `+5¢`, bisa diatur ke Pro `±3¢`, Standar `±5¢`, atau Santai `±8¢`) lengkap dengan rentang frekuensi Hz eksak.
  - 7 preset setelan gitar (*Standard E, Drop D, Half-Step Down Eb, D Standard, Open G, DADGAD, Drop C*) + mode Kromatik + kunci manual per senar.
  - Nada acuan senar offline menggunakan synthesizer petikan gitar **Karplus-Strong**.
- **Engine DSP Khusus Suara Gitar (Native Android Kotlin)**:
  - Filter Notch 50 Hz + High-Pass Butterworth orde-4 (62 Hz) untuk meredam hum listrik dan getaran rendah.
  - Deteksi nada **YIN (CMNDF)** + interpolasi parabolik + proteksi oktaf Low-E2.
  - **Pluck-Attack Blanking & Pitch Stability Gate**: melewati lonjakan nada sesaat pada awal petikan agar jarum langsung mengunci nada *sustain* yang stabil.
  - **Validasi Harmonik Goertzel**: menyaring suara bicara, tepukan, kipas, dan siulan murni tanpa merusak kepekaan senar tipis bawah (High E4).
- **Panduan 46 Kunci Gitar + Arsip Dipelajari**:
  - Kategori *Dasar/Pemula, Mayor, Minor, Kunci 7, Sus/Add9 & Power Chord* dengan diagram fretboard, nomor jari, posisi per senar, tips bermain, dan pratinjau suara kunci offline.
  - Fitur **Arsipkan** untuk memindahkan kunci yang sudah dikuasai ke tab **Arsip** (tersimpan lokal di perangkat) dan dapat dikembalikan kapan saja.

## Menjalankan & Build

```bash
flutter pub get
flutter analyze
flutter test
cd android && ./gradlew :app:testDebugUnitTest && cd ..
flutter build apk --release
```
