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
  _inicializarAdsEmSegundoPlano();
  final prefs = await SharedPreferences.getInstance();
  runApp(CalcKmApp(prefs: prefs));
}

void _inicializarAdsEmSegundoPlano() async {
  try {
    final params = ConsentRequestParameters();
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () async {
        if (await ConsentInformation.instance.isConsentFormAvailable()) {
          ConsentForm.loadAndShowConsentFormIfRequired((_) {});
        }
        MobileAds.instance.initialize();
      },
      (_) {
        MobileAds.instance.initialize();
      },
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
  late bool _modoEscuro;
  late bool _cadastrado;

  @override
  void initState() {
    super.initState();
    _modoEscuro = widget.prefs.getBool('modo_escuro') ?? false;
    _cadastrado = (widget.prefs.getString('user_nome') ?? '').isNotEmpty;
  }

  void _alternarTema() {
    setState(() {
      _modoEscuro = !_modoEscuro;
    });
    widget.prefs.setBool('modo_escuro', _modoEscuro);
  }

  void _concluirCadastro() {
    setState(() {
      _cadastrado = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeClaro = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF059669),
        primary: const Color(0xFF059669),
        surface: Colors.white,
        brightness: Brightness.light,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );

    final themeEscuro = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0F172A),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF10B981),
        primary: const Color(0xFF10B981),
        surface: const Color(0xFF1E293B),
        brightness: Brightness.dark,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF1E293B),
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );

    return MaterialApp(
      title: 'Calc Km',
      debugShowCheckedModeBanner: false,
      theme: _modoEscuro ? themeEscuro : themeClaro,
      home: _cadastrado
          ? TelaPrincipal(
              prefs: widget.prefs,
              modoEscuro: _modoEscuro,
              onAlternarTema: _alternarTema,
            )
          : TelaBoasVindas(
              prefs: widget.prefs,
              onConcluir: _concluirCadastro,
            ),
    );
  }
}

class TelaBoasVindas extends StatefulWidget {
  final SharedPreferences prefs;
  final VoidCallback onConcluir;
  const TelaBoasVindas({super.key, required this.prefs, required this.onConcluir});

  @override
  State<TelaBoasVindas> createState() => _TelaBoasVindasState();
}

class _TelaBoasVindasState extends State<TelaBoasVindas> {
  final _nomeCtrl = TextEditingController();
  String _veiculo = 'Carro';

  void _salvar() {
    final nome = _nomeCtrl.text.trim();
    if (nome.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Digite seu primeiro nome ou apelido para continuar.')),
      );
      return;
    }
    widget.prefs.setString('user_nome', nome);
    widget.prefs.setString('user_veiculo', _veiculo);
    if (_veiculo == 'Moto') {
      widget.prefs.setDouble('consumo_km_l', 35.0);
      widget.prefs.setDouble('manutencao_km', 0.08);
      widget.prefs.setDouble('meta_km', 1.30);
    }
    widget.onConcluir();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.speed_rounded, size: 64, color: Color(0xFF059669)),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Bem-vindo ao Calc Km',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Configure seu perfil rápido em 3 segundos. Seus dados ficam salvos apenas no seu aparelho.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),
                const SizedBox(height: 28),
                TextField(
                  controller: _nomeCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Seu primeiro nome ou apelido',
                    hintText: 'Ex: Carlos',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 20),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Qual veículo você usa?', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _BotaoVeiculo(
                        titulo: 'Carro',
                        icone: Icons.directions_car_filled_rounded,
                        selecionado: _veiculo == 'Carro',
                        onTap: () => setState(() => _veiculo = 'Carro'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _BotaoVeiculo(
                        titulo: 'Moto',
                        icone: Icons.two_wheeler_rounded,
                        selecionado: _veiculo == 'Moto',
                        onTap: () => setState(() => _veiculo = 'Moto'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _salvar,
                    child: const Text('COMEÇAR AGORA', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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

class _BotaoVeiculo extends StatelessWidget {
  final String titulo;
  final IconData icone;
  final bool selecionado;
  final VoidCallback onTap;

  const _BotaoVeiculo({
    required this.titulo,
    required this.icone,
    required this.selecionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const corAtiva = Color(0xFF059669);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selecionado ? corAtiva.withOpacity(0.15) : Colors.transparent,
          border: Border.all(color: selecionado ? corAtiva : Colors.grey.shade400, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icone, size: 32, color: selecionado ? corAtiva : Colors.grey),
            const SizedBox(height: 6),
            Text(
              titulo,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: selecionado ? corAtiva : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BannerAdTopoSeguro extends StatefulWidget {
  const BannerAdTopoSeguro({super.key});

  @override
  State<BannerAdTopoSeguro> createState() => _BannerAdTopoSeguroState();
}

class _BannerAdTopoSeguroState extends State<BannerAdTopoSeguro> {
  BannerAd? _bannerAd;
  bool _carregado = false;

  // ID de teste oficial do Google AdMob. Substitua pelo seu ID real antes de publicar na Play Store.
  final String _adUnitId = 'ca-app-pub-3940256099942544/9214589741';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bannerAd == null) {
      _carregarBanner();
    }
  }

  Future<void> _carregarBanner() async {
    try {
