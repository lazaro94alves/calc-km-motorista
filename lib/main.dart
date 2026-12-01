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
            const BannerTopo(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.speed_rounded, color: Color(0xFF059669), size: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Calc Km', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        Text('Olá, $nome • $veiculo (R\$ ${custoKm.toStringAsFixed(2)}/km)', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                  IconButton(onPressed: widget.onTema, icon: Icon(widget.escuro ? Icons.light_mode : Icons.dark_mode)),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _aba,
                children: [
                  AbaCorrida(
                    custoKm: custoKm,
                    metaKm: widget.prefs.getDouble('meta_km') ?? 1.80,
                    metaHora: widget.prefs.getDouble('meta_hora') ?? 35.0,
                    numFn: _num,
                    onAdd: _addDia,
                  ),
                  AbaVeiculo(prefs: widget.prefs, numFn: _num, onSave: () => setState(() {})),
                  AbaFecharDia(
                    prefs: widget.prefs,
                    custoKm: custoKm,
                    fixoDia: widget.prefs.getDouble('custo_fixo_dia') ?? 0.0,
                    metaDia: widget.prefs.getDouble('meta_diaria_livre') ?? 150.0,
                    numFn: _num,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _aba,
        onDestinationSelected: (i) => setState(() => _aba = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.calculate_outlined), selectedIcon: Icon(Icons.calculate), label: 'Corrida'),
          NavigationDestination(icon: Icon(Icons.directions_car_outlined), selectedIcon: Icon(Icons.directions_car), label: 'Meu Veículo'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Fechar Dia'),
        ],
      ),
    );
  }
}

class AbaCorrida extends StatefulWidget {
  final double custoKm, metaKm, metaHora;
  final double Function(String) numFn;
  final void Function(double, double, double) onAdd;
  const AbaCorrida({super.key, required this.custoKm, required this.metaKm, required this.metaHora, required this.numFn, required this.onAdd});
  @override
  State<AbaCorrida> createState() => _AbaCorridaState();
}

class _AbaCorridaState extends State<AbaCorrida> {
  final _val = TextEditingController(), _busca = TextEditingController(), _viagem = TextEditingController(), _min = TextEditingController();
  bool _part = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.numFn(_val.text), km = widget.numFn(_busca.text) + widget.numFn(_viagem.text), m = widget.numFn(_min.text);
    final custo = km * widget.custoKm, lucro = v - custo;
    final rKm = km > 0 ? v / km : 0.0, rHora = m > 0 ? v / (m / 60.0) : 0.0;
    final partIda = (km * widget.metaKm) + custo;
    final okKm = rKm >= widget.metaKm, okH = m <= 0 ? true : rHora >= widget.metaHora, tem = v > 0 && km > 0;

    Color cor = Colors.grey;
    String msg = 'Preencha os dados da corrida';
    if (tem) {
      if (lucro <= 0 || (!okKm && !okH)) { cor = const Color(0xFFDC2626); msg = 'NÃO COMPENSA'; }
      else if (okKm && okH) { cor = const Color(0xFF059669); msg = 'CORRIDA EXCELENTE'; }
      else { cor = const Color(0xFFD97706); msg = 'ATENÇÃO (1 meta atingida)'; }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: ChoiceChip(label: const Center(child: Text('Corrida App')), selected: !_part, onSelected: (_) => setState(() => _part = false))),
              const SizedBox(width: 8),
              Expanded(child: ChoiceChip(label: const Center(child: Text('Orçar Particular')), selected: _part, onSelected: (_) => setState(() => _part = true))),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  if (!_part) ...[_campo(_val, 'Valor da Corrida (R\$)'), const SizedBox(height: 8)],
                  Row(children: [
                    Expanded(child: _campo(_busca, 'Km Busca')),
                    const SizedBox(width: 8),
                    Expanded(child: _campo(_viagem, 'Km Viagem')),
                  ]),
                  if (!_part) ...[const SizedBox(height: 8), _campo(_min, 'Tempo Total (min)')],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_part)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Text('Preço Sugerido Particular', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('Somente Ida: R\$ ${partIda.toStringAsFixed(2)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                    Text('Ida e Volta: R\$ ${(partIda * 1.65).toStringAsFixed(2)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: cor.withOpacity(0.15), borderRadius: BorderRadius.circular(10), border: Border.all(color: cor)),
                      child: Center(child: Text(msg, style: TextStyle(color: cor, fontWeight: FontWeight.bold))),
                    ),
                    const SizedBox(height: 12),
                    const Text('Lucro Líquido Estimado', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    Text('R\$ ${lucro.toStringAsFixed(2)}', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: tem ? cor : null)),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Text('R\$/Km: ${rKm.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('R\$/Hora: ${rHora.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('Custo: R\$ ${custo.toStringAsFixed(2)}', style: const TextStyle(color: Colors.grey)),
                      ],
                    ),
                    if (tem) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                          onPressed: () => widget.onAdd(v, km, m),
                          icon: const Icon(Icons.add_task),
                          label: const Text('Adicionar ao Fechamento do Dia'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          TextButton.icon(
