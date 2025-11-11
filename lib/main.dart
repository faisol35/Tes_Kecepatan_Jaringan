import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:math';
import 'dart:convert';

void main() {
  runApp(const InternetSpeedTestApp());
}

// =========================================================
// MODEL DATA RIWAYAT (Untuk Penyimpanan Lokal)
// =========================================================
class SpeedTestResult {
  final String download;
  final String upload;
  final DateTime date;

  SpeedTestResult({
    required this.download,
    required this.upload,
    required this.date,
  });

  // Konversi dari objek ke Map (JSON) untuk disimpan
  Map<String, dynamic> toJson() => {
    'download': download,
    'upload': upload,
    'date': date.toIso8601String(),
  };

  // Membuat objek dari Map (JSON)
  factory SpeedTestResult.fromJson(Map<String, dynamic> json) =>
      SpeedTestResult(
        download: json['download'] as String,
        upload: json['upload'] as String,
        date: DateTime.parse(json['date'] as String),
      );
}

// =========================================================
// 1. WIDGET UTAMA & NAVIGATOR
// =========================================================

class InternetSpeedTestApp extends StatelessWidget {
  const InternetSpeedTestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Speed Test Flutter',
      theme: ThemeData(
        primarySwatch: Colors.cyan,
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.cyan.shade700,
          foregroundColor: Colors.white,
        ),
      ),
      home: const MainNavigator(),
    );
  }
}

class MainNavigator extends StatefulWidget {
  const MainNavigator({super.key});

  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  int _selectedIndex = 0;

  final List<Widget> _screens = [
    const SpeedTestScreen(),
    const HistoryScreen(),
    const SettingsScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.speed), label: 'Tes'),
          BottomNavigationBarItem(icon: Icon(Icons.history), label: 'Riwayat'),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.cyan.shade700,
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
      ),
    );
  }
}

// =========================================================
// 2. HALAMAN 1: SPEED TEST SCREEN (Logika + Perbaikan)
// =========================================================

class SpeedTestScreen extends StatefulWidget {
  const SpeedTestScreen({super.key});

  @override
  State<SpeedTestScreen> createState() => _SpeedTestScreenState();
}

class _SpeedTestScreenState extends State<SpeedTestScreen> {
  // Variabel State
  bool isTesting = false;
  String downloadSpeed = "0.00 Mbps";
  String uploadSpeed = "0.00 Mbps";
  String status = "Tekan Mulai untuk menguji...";

  // URL Uji yang stabil
  final String downloadUrl = "https://proof.ovh.net/files/10Mb.dat";

  // --- Fungsi Penyimpanan ---
  Future<void> _saveResult(String down, String up) async {
    final prefs = await SharedPreferences.getInstance();
    final newResult = SpeedTestResult(
      download: down,
      upload: up,
      date: DateTime.now(),
    );

    final String? historyJsonString = prefs.getString('speed_history');
    List<SpeedTestResult> history = [];

    if (historyJsonString != null) {
      final List<dynamic> jsonList = jsonDecode(historyJsonString);
      history = jsonList.map((item) => SpeedTestResult.fromJson(item)).toList();
    }

    history.insert(0, newResult);
    if (history.length > 20) {
      history = history.sublist(0, 20);
    }

    final newHistoryJson = jsonEncode(history.map((r) => r.toJson()).toList());
    await prefs.setString('speed_history', newHistoryJson);
  }

  // --- Logika Download (dengan Timeout) ---
  Future<void> runDownloadTest() async {
    setState(() {
      isTesting = true;
      status = "Menguji kecepatan Download...";
      downloadSpeed = "0.00 Mbps";
    });

    final startTime = DateTime.now();

    try {
      final response = await http
          .get(Uri.parse(downloadUrl))
          // PERBAIKAN STUCK: Menambahkan timeout 30 detik
          .timeout(
            const Duration(seconds: 30),
            onTimeout: () {
              throw TimeoutException('Koneksi habis waktu setelah 30 detik.');
            },
          );

      if (response.statusCode == 200) {
        final endTime = DateTime.now();
        final duration = endTime.difference(startTime).inMilliseconds;
        final downloadedBytes = response.bodyBytes.length;

        if (duration > 0) {
          final speedMbps =
              (downloadedBytes / duration) * 8 * 1000 / (1024 * 1024);

          setState(() {
            downloadSpeed = "${speedMbps.toStringAsFixed(2)} Mbps";
            status = "Download Selesai. Siap menguji Upload...";
          });
        } else {
          setState(() {
            status = "Waktu pengujian terlalu cepat (0ms).";
          });
        }
      } else {
        throw Exception("Gagal mengunduh file. Status: ${response.statusCode}");
      }
    } on TimeoutException catch (e) {
      setState(() {
        status = "Tes Gagal: Waktu Koneksi Habis ($e)";
      });
    } catch (e) {
      setState(() {
        status = "Download Gagal: ${e.toString()}";
      });
    }
  }

  // Logika Upload (Simulasi)
  Future<void> runUploadTest() async {
    setState(() {
      status = "Menguji kecepatan Upload...";
      uploadSpeed = "0.00 Mbps";
    });

    await Future.delayed(const Duration(seconds: 2));

    setState(() {
      uploadSpeed =
          "${(Random().nextDouble() * 10 + 1).toStringAsFixed(2)} Mbps (Simulasi)";
      status = "Tes Selesai!";
    });
  }

  // Fungsi Utama Tes (dengan Logika Penyimpanan)
  Future<void> runFullTest() async {
    setState(() {
      isTesting = true;
      downloadSpeed = "0.00 Mbps";
      uploadSpeed = "0.00 Mbps";
    });

    await runDownloadTest();
    String finalDownloadSpeed = downloadSpeed;
    String finalUploadSpeed = "N/A";

    if (status.contains("Download Selesai")) {
      await runUploadTest();
      finalUploadSpeed = uploadSpeed;

      // Simpan hasil ke SharedPreferences untuk riwayat Real Time
      await _saveResult(finalDownloadSpeed, finalUploadSpeed);
    }

    setState(() {
      isTesting = false;
    });
  }

  // Widget Pembantu untuk Kartu Hasil (Termasuk Perbaikan Overflow)
  Widget _buildResultCard({
    required String title,
    required String speed,
    required Color color,
    required bool isMeasuring,
  }) {
    // PERBAIKAN OVERFLOW: Menggunakan Expanded pada Text
    final speedTextWidget = Expanded(
      child: Text(
        speed,
        style: TextStyle(
          fontSize: 40,
          fontWeight: FontWeight.bold,
          color: color,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );

    return Card(
      elevation: 5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                speedTextWidget,
                if (isMeasuring)
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: color,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Mulai Tes',
        ), // Mengganti judul sesuai permintaan Anda
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Tombol Kontrol
            ElevatedButton(
              onPressed: isTesting ? null : runFullTest,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 18),
                backgroundColor: Colors.cyan,
                foregroundColor: Colors.white,
              ),
              // PROPERTI CHILD YANG HILANG: DITAMBAHKAN KEMBALI
              child: Text(
                isTesting ? "Sedang Menguji..." : "Mulai Tes Kecepatan",
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            const SizedBox(height: 30),

            // Status Tes
            Center(
              child: Text(
                status,
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  color: Colors.grey.shade600,
                  fontSize: 16,
                ),
                textAlign: TextAlign.center,
              ),
            ),

            const SizedBox(height: 30),

            // Indikator Loading
            if (isTesting)
              const Center(
                child: CircularProgressIndicator(color: Colors.cyan),
              ),

            if (isTesting) const SizedBox(height: 30),

            // Kartu Hasil Download
            _buildResultCard(
              title: "Kecepatan Download",
              speed: downloadSpeed,
              color: Colors.blue.shade700,
              isMeasuring: isTesting && status.contains("Download"),
            ),

            const SizedBox(height: 20),

            // Kartu Hasil Upload
            _buildResultCard(
              title: "Kecepatan Upload",
              speed: uploadSpeed,
              color: Colors.green.shade700,
              isMeasuring: isTesting && status.contains("Upload"),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================
// 3. HALAMAN 2: RIWAYAT (Real Time Loading)
// =========================================================

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Future<List<SpeedTestResult>>? _historyFuture;

  @override
  void initState() {
    super.initState();
    _historyFuture = _loadHistory(); // Muat data saat widget dibuat
  }

  // Muat data dari SharedPreferences
  Future<List<SpeedTestResult>> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final String? historyJsonString = prefs.getString('speed_history');

    if (historyJsonString == null) {
      return [];
    }

    final List<dynamic> jsonList = jsonDecode(historyJsonString);
    return jsonList.map((item) => SpeedTestResult.fromJson(item)).toList();
  }

  // Format Waktu
  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Tes Kecepatan')),
      body: FutureBuilder<List<SpeedTestResult>>(
        future: _historyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error memuat data: ${snapshot.error}'));
          }

          final history = snapshot.data;

          if (history == null || history.isEmpty) {
            return const Center(
              child: Text(
                'Belum ada riwayat tes.\nJalankan tes di halaman utama!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            );
          }

          // Menampilkan data riwayat
          return ListView.builder(
            padding: const EdgeInsets.all(16.0),
            itemCount: history.length,
            itemBuilder: (context, index) {
              final item = history[index];
              final dateString = _formatDate(item.date);

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: 4,
                child: ListTile(
                  title: Text('Tes pada $dateString'),
                  subtitle: Text(
                    'Download: ${item.download} | Upload: ${item.upload}',
                  ),
                  trailing: const Icon(
                    Icons.check_circle,
                    size: 20,
                    color: Colors.cyan,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// =========================================================
// 4. HALAMAN 3: PENGATURAN
// =========================================================

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Aplikasi')),
      body: ListView(
        children: const <Widget>[
          ListTile(
            title: Text('Server Pengujian'),
            subtitle: Text('Pilih server pengujian (saat ini OVH)'),
            leading: Icon(Icons.public),
          ),
          ListTile(
            title: Text('Satuan Kecepatan'),
            subtitle: Text('Mbps (Megabit per detik)'),
            leading: Icon(Icons.settings_input_svideo),
          ),
          Divider(),
          ListTile(
            title: Text('Tentang Aplikasi'),
            subtitle: Text('Versi 1.0.0, dibuat dengan Flutter'),
            leading: Icon(Icons.info_outline),
          ),
        ],
      ),
    );
  }
}
