import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  _iniciarAds();
  final prefs = await SharedPreferences.getInstance();
  runApp(CalcKmApp(prefs: prefs));
}

void _iniciarAds() async {
  try {
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        if (await ConsentInformation.instance.isConsentFormAvailable()) {
          ConsentForm.loadAndShowConsentFormIfRequired((_) {});
        }
        MobileAds.instance.initialize();
      },
      (_) => MobileAds.instance.initialize(),
    );
  } catch (_) {}
}

class CalcKmApp extends StatefulWidget {
  final SharedPreferences prefs;
  const CalcKmApp({super.key, required this.prefs});
  @override
  State<CalcKmApp> createState() => _CalcKmAppState();
}

class _CalcKmAppState extends State<CalcKmApp> {
  late bool _escuro;
  late bool _ok;

  @override
  void initState() {
    super.initState();
    _escuro = widget.prefs.getBool('modo_escuro') ?? false;
    _ok = (widget.prefs.getString('user_nome') ?? '').isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    const verde = Color(0xFF059669);
    return MaterialApp(
      title: 'Calc Km',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: _escuro ? Brightness.dark : Brightness.light,
        scaffoldBackgroundColor: _escuro ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        colorScheme: ColorScheme.fromSeed(
          seedColor: verde,
          primary: _escuro ? const Color(0xFF10B981) : verde,
          brightness: _escuro ? Brightness.dark : Brightness.light,
        ),
      ),
      home: _ok
          ? TelaPrincipal(
              prefs: widget.prefs,
              escuro: _escuro,
              onTema: () {
                setState(() => _escuro = !_escuro);
                widget.prefs.setBool('modo_escuro', _escuro);
              },
            )
          : TelaBoasVindas(
              prefs: widget.prefs,
              onOk: () => setState(() => _ok = true),
            ),
    );
  }
}

class TelaBoasVindas extends StatefulWidget {
  final SharedPreferences prefs;
  final VoidCallback onOk;
  const TelaBoasVindas({super.key, required this.prefs, required this.onOk});
  @override
  State<TelaBoasVindas> createState() => _TelaBoasVindasState();
}

class _TelaBoasVindasState extends State<TelaBoasVindas> {
  final _nome = TextEditingController();
  String _veiculo = 'Carro';

  void _salvar() {
    if (_nome.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Digite seu nome ou apelido.')));
      return;
    }
    widget.prefs.setString('user_nome', _nome.text.trim());
    widget.prefs.setString('user_veiculo', _veiculo);
    if (_veiculo == 'Moto') {
      widget.prefs.setDouble('consumo_km_l', 35.0);
      widget.prefs.setDouble('manutencao_km', 0.08);
      widget.prefs.setDouble('meta_km', 1.30);
    }
    widget.onOk();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(Icons.speed_rounded, size: 68, color: Color(0xFF059669)),
                const SizedBox(height: 12),
                const Text('Bem-vindo ao Calc Km', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text('Cadastro rápido local. Sem senha e sem internet.', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 24),
                TextField(
                  controller: _nome,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Seu primeiro nome ou apelido',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: ['Carro', 'Moto'].map((v) {
                    final sel = _veiculo == v;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: v == 'Carro' ? 6 : 0, left: v == 'Moto' ? 6 : 0),
                        child: InkWell(
                          onTap: () => setState(() => _veiculo = v),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            decoration: BoxDecoration(
                              color: sel ? const Color(0xFF059669).withOpacity(0.15) : null,
                              border: Border.all(color: sel ? const Color(0xFF059669) : Colors.grey, width: 2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Icon(v == 'Carro' ? Icons.directions_car : Icons.two_wheeler, size: 32, color: sel ? const Color(0xFF059669) : Colors.grey),
                                Text(v, style: TextStyle(fontWeight: FontWeight.bold, color: sel ? const Color(0xFF059669) : null)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                    onPressed: _salvar,
                    child: const Text('COMEÇAR AGORA', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BannerTopo extends StatefulWidget {
  const BannerTopo({super.key});
  @override
  State<BannerTopo> createState() => _BannerTopoState();
}

class _BannerTopoState extends State<BannerTopo> {
  BannerAd? _ad;
  bool _ok = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ad == null) _load();
  }

  Future<void> _load() async {
    try {
      final w = MediaQuery.of(context).size.width.truncate();
      final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(w);
      if (size == null) return;
      final banner = BannerAd(
        adUnitId: 'ca-app-pub-3940256099942544/9214589741',
        size: size,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (a) {
            if (mounted) setState(() { _ad = a as BannerAd; _ok = true; });
          },
          onAdFailedToLoad: (a, _) => a.dispose(),
        ),
      );
      await banner.load();
    } catch (_) {}
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ok || _ad == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      height: _ad!.size.height.toDouble() + 4,
      alignment: Alignment.center,
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.25)))),
      child: SizedBox(width: _ad!.size.width.toDouble(), height: _ad!.size.height.toDouble(), child: AdWidget(ad: _ad!)),
    );
  }
}

class TelaPrincipal extends StatefulWidget {
  final SharedPreferences prefs;
  final bool escuro;
  final VoidCallback onTema;
  const TelaPrincipal({super.key, required this.prefs, required this.escuro, required this.onTema});
  @override
  State<TelaPrincipal> createState() => _TelaPrincipalState();
}

class _TelaPrincipalState extends State<TelaPrincipal> {
  int _aba = 0;

  double _num(String s) => double.tryParse(s.trim().replaceAll(',', '.')) ?? 0.0;

  double get custoKm {
    final p = widget.prefs.getDouble('preco_comb') ?? 6.10;
    final c = widget.prefs.getDouble('consumo_km_l') ?? 10.5;
    final m = widget.prefs.getDouble('manutencao_km') ?? 0.15;
    return (c > 0 ? p / c : 0.0) + m;
  }

  void _addDia(double v, double km, double min) {
    final hoje = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final salvo = widget.prefs.getString('dia_data') ?? hoje;
    widget.prefs.setString('dia_data', hoje);
    widget.prefs.setDouble('dia_bruto', (salvo == hoje ? (widget.prefs.getDouble('dia_bruto') ?? 0.0) : 0.0) + v);
    widget.prefs.setDouble('dia_km', (salvo == hoje ? (widget.prefs.getDouble('dia_km') ?? 0.0) : 0.0) + km);
    widget.prefs.setDouble('dia_min', (salvo == hoje ? (widget.prefs.getDouble('dia_min') ?? 0.0) : 0.0) + min);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adicionado ao Fechamento de Hoje!'), backgroundColor: Color(0xFF059669)));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final nome = widget.prefs.getString('user_nome') ?? 'Motorista';
    final veiculo = widget.prefs.getString('user_veiculo') ?? 'Carro';

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            
