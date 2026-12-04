import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:intl/intl.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final prefs = await SharedPreferences.getInstance();
  runApp(CalcKmApp(prefs: prefs));
  Future.delayed(const Duration(seconds: 1), _iniciarAds);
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

Future<void> abrirLinkExterno(BuildContext context, Uri uri) async {
  try {
    final intent = AndroidIntent(
      action: 'action_view',
      data: uri.toString(),
    );
    await intent.launch();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o link no aparelho.')),
      );
    }
  }
}

class HoraMinFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (newValue.text.length < oldValue.text.length &&
        digits.length == oldValue.text.replaceAll(RegExp(r'[^0-9]'), '').length &&
        digits.isNotEmpty) {
      digits = digits.substring(0, digits.length - 1);
    }
    if (digits.length > 4) digits = digits.substring(0, 4);
    if (digits.isEmpty) {
      return const TextEditingValue(text: '', selection: TextSelection.collapsed(offset: 0));
    }
    final h1 = digits.isNotEmpty ? digits[0] : '_';
    final h2 = digits.length > 1 ? digits[1] : '_';
    final m1 = digits.length > 2 ? digits[2] : '_';
    final m2 = digits.length > 3 ? digits[3] : '_';
    final formatted = '$h1$h2 : $m1$m2';
    final posMap = List<int>.of([0, 1, 2, 6, 7]);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: posMap[digits.length]),
    );
  }
}

double parseTempoMinutos(String s) {
  final d = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.isEmpty) return 0.0;
  final h = int.tryParse(d.substring(0, d.length >= 2 ? 2 : 1)) ?? 0;
  final mStr = d.length > 2 ? d.substring(2) : '';
  final m = mStr.isEmpty ? 0 : (int.tryParse(mStr) ?? 0);
  return (h * 60 + m).toDouble();
}

String formatMinutosParaHHMM(double minTotal) {
  if (minTotal <= 0) return '';
  final total = minTotal.round();
  final h = (total ~/ 60).clamp(0, 99).toString().padLeft(2, '0');
  final m = (total % 60).toString().padLeft(2, '0');
  return '$h : $m';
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
              onReset: () => setState(() => _ok = false),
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
                const Text('Cadastro rápido no aparelho. Sem senha e sem internet.', style: TextStyle(color: Colors.grey), textAlign: TextAlign.center),
                const SizedBox(height: 24),
                TextField(
                  controller: _nome,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Digite seu primeiro nome ou apelido',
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
class BannerAdBox extends StatefulWidget {
  final bool topo;
  const BannerAdBox({super.key, this.topo = true});
  @override
  State<BannerAdBox> createState() => _BannerAdBoxState();
}

class _BannerAdBoxState extends State<BannerAdBox> {
  BannerAd? _ad;
  bool _ok = false;
  Timer? _retry;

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
        adUnitId: 'ca-app-pub-1196327630205654/4838010548',
        size: size,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (a) {
            if (mounted) setState(() { _ad = a as BannerAd; _ok = true; });
          },
          onAdFailedToLoad: (a, _) {
            a.dispose();
            _retry?.cancel();
            _retry = Timer(const Duration(seconds: 3), () {
              if (mounted && !_ok) _load();
            });
          },
        ),
      );
      await banner.load();
    } catch (_) {}
  }

  @override
  void dispose() {
    _retry?.cancel();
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
      decoration: widget.topo
          ? BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.25))))
          : null,
      child: SizedBox(width: _ad!.size.width.toDouble(), height: _ad!.size.height.toDouble(), child: AdWidget(ad: _ad!)),
    );
  }
}

class TelaPrincipal extends StatefulWidget {
  final SharedPreferences prefs;
  final bool escuro;
  final VoidCallback onTema;
  final VoidCallback onReset;
  const TelaPrincipal({super.key, required this.prefs, required this.escuro, required this.onTema, required this.onReset});
  @override
  State<TelaPrincipal> createState() => _TelaPrincipalState();
}

class _TelaPrincipalState extends State<TelaPrincipal> {
  int _aba = 0;

  double _num(String s) => double.tryParse(s.trim().replaceAll(',', '.')) ?? 0.0;

  double get custoKm {
    final p = widget.prefs.getDouble('preco_comb') ?? 0.0;
    final c = widget.prefs.getDouble('consumo_km_l') ?? 0.0;
    final m = widget.prefs.getDouble('manutencao_km') ?? 0.0;
    return (c > 0 ? p / c : 0.0) + m;
  }

  void _addDia(double v, double km, double min) {
    final hoje = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final salvo = widget.prefs.getString('dia_data') ?? hoje;
    widget.prefs.setString('dia_data', hoje);
    widget.prefs.setDouble('dia_bruto', (salvo == hoje ? (widget.prefs.getDouble('dia_bruto') ?? 0.0) : 0.0) + v);
    widget.prefs.setDouble('dia_km', (salvo == hoje ? (widget.prefs.getDouble('dia_km') ?? 0.0) : 0.0) + km);
    widget.prefs.setDouble('dia_min', (salvo == hoje ? (widget.prefs.getDouble('dia_min') ?? 0.0) : 0.0) + min);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Corrida salva nos ganhos de hoje!'), backgroundColor: Color(0xFF059669)));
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
            const BannerAdBox(topo: true),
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
                        Text('Olá, $nome • $veiculo (Gasto: R\$ ${custoKm.toStringAsFixed(2)}/km)', style: const TextStyle(fontSize: 12, color: Colors.grey)),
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
                    metaKm: widget.prefs.getDouble('meta_km') ?? 0.0,
                    metaHora: widget.prefs.getDouble('meta_hora') ?? 0.0,
                    numFn: _num,
                    onAdd: _addDia,
                  ),
                  AbaVeiculo(prefs: widget.prefs, numFn: _num, onSave: () => setState(() {})),
                  AbaFecharDia(
                    prefs: widget.prefs,
                    custoKm: custoKm,
                    fixoDia: widget.prefs.getDouble('custo_fixo_dia') ?? 0.0,
                    metaDia: widget.prefs.getDouble('meta_diaria_livre') ?? 0.0,
                    numFn: _num,
                    onReset: widget.onReset,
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
  final _val = TextEditingController(), _busca = TextEditingController(), _viagem = TextEditingController(), _tempo = TextEditingController();
  bool _part = false;

  void _abrirMaps() async {
    try {
      const intent = AndroidIntent(
        action: 'action_view',
        data: 'geo:0,0?q=',
      );
      await intent.launch();
    } catch (_) {
      if (mounted) {
        abrirLinkExterno(context, Uri.https('maps.' + 'google.com', '/'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.numFn(_val.text);
    final km = widget.numFn(_busca.text) + widget.numFn(_viagem.text);
    final m = parseTempoMinutos(_tempo.text);
    final custo = km * widget.custoKm;
    final lucro = v - custo;
    final rKm = km > 0 ? v / km : 0.0;
    final rHora = m > 0 ? v / (m / 60.0) : 0.0;
    final partIda = (km * widget.metaKm) + custo;
    final okKm = rKm >= widget.metaKm;
    final okH = m <= 0 ? true : rHora >= widget.metaHora;
    final tem = v > 0 && km > 0;

    Color cor = Colors.grey;
    String msg = 'Preencha os dados da corrida acima';
    if (tem) {
      if (lucro <= 0 || (!okKm && !okH)) {
        cor = const Color(0xFFDC2626);
        msg = 'NÃO COMPENSA (Abaixo da sua meta)';
      } else if (okKm && okH) {
        cor = const Color(0xFF059669);
        msg = 'CORRIDA EXCELENTE (Bateu as metas)';
      } else {
        cor = const Color(0xFFD97706);
        msg = 'ATENÇÃO (Bateu só 1 meta)';
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('Corrida de Aplicativo', style: TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)),
                  selected: !_part,
                  onSelected: (_) => setState(() => _part = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('Corrida Particular', style: TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)),
                  selected: _part,
                  onSelected: (_) => setState(() => _part = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  if (!_part) ...[
                    _campo(_val, 'Quanto você vai ganhar na corrida (R\$)'),
                    const SizedBox(height: 8),
                  ],
                  Row(children: [
                    Expanded(child: _campo(_busca, 'Km até o passageiro')),
                    const SizedBox(width: 8),
                    Expanded(child: _campo(_viagem, 'Km até o destino')),
                  ]),
                  if (!_part) ...[
                    const SizedBox(height: 8),
                    _campoTempo(_tempo, 'Tempo da corrida (Horas : Minutos)'),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _abrirMaps,
                      icon: const Icon(Icons.gps_fixed, size: 20),
                      label: const Text('Abrir Google Maps para ver distância', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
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
                    const Text('Valor Sugerido para Cobrar do Passageiro', style: TextStyle(fontWeight: FontWeight.bold)),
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
                      child: Center(child: Text(msg, style: TextStyle(color: cor, fontWeight: FontWeight.bold, fontSize: 13))),
                    ),
                    const SizedBox(height: 12),
                    const Text('Seu Lucro Livre Nesta Corrida', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    Text('R\$ ${lucro.toStringAsFixed(2)}', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: tem ? cor : null)),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Text('Ganho/Km: R\$ ${rKm.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        Text('Ganho/Hora: R\$ ${rHora.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        Text('Gasto: R\$ ${custo.toStringAsFixed(2)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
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
                          label: const Text('Salvar corrida nos ganhos de hoje'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          TextButton.icon(
            onPressed: () { _val.clear(); _busca.clear(); _viagem.clear(); _tempo.clear(); setState(() {}); },
            icon: const Icon(Icons.refresh),
            label: const Text('Apagar campos / Nova corrida'),
          ),
        ],
      ),
    );
  }

  Widget _campo(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: l, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      );

  Widget _campoTempo(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [HoraMinFormatter()],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: l,
          hintText: '__ : __',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}
class AbaVeiculo extends StatefulWidget {
  final SharedPreferences prefs;
  final double Function(String) numFn;
  final VoidCallback onSave;
  const AbaVeiculo({super.key, required this.prefs, required this.numFn, required this.onSave});
  @override
  State<AbaVeiculo> createState() => _AbaVeiculoState();
}

class _AbaVeiculoState extends State<AbaVeiculo> {
  late TextEditingController _comb, _cons, _man, _fixo, _mKm, _mHora, _mDia;
  final _pGas = TextEditingController(), _pEta = TextEditingController(), _pDie = TextEditingController();
  final _cEta = TextEditingController(), _cDie = TextEditingController();
  late String _tipoComb;

  String _txt(String k, int dec) {
    final v = widget.prefs.getDouble(k);
    return (v != null && v > 0) ? v.toStringAsFixed(dec) : '';
  }

  @override
  void initState() {
    super.initState();
    _tipoComb = widget.prefs.getString('tipo_comb') ?? 'Gasolina';
    _comb = TextEditingController(text: _txt('preco_comb', 2));
    _cons = TextEditingController(text: _txt('consumo_km_l', 1));
    _man = TextEditingController(text: _txt('manutencao_km', 2));
    _fixo = TextEditingController(text: _txt('custo_fixo_dia', 2));
    _mKm = TextEditingController(text: _txt('meta_km', 2));
    _mHora = TextEditingController(text: _txt('meta_hora', 2));
    _mDia = TextEditingController(text: _txt('meta_diaria_livre', 2));
  }

  void _mudarComb(String tipo) {
    setState(() {
      _tipoComb = tipo;
    });
  }

  void _salvar() {
    widget.prefs.setString('tipo_comb', _tipoComb);
    widget.prefs.setDouble('preco_comb', widget.numFn(_comb.text));
    widget.prefs.setDouble('consumo_km_l', widget.numFn(_cons.text));
    widget.prefs.setDouble('manutencao_km', widget.numFn(_man.text));
    widget.prefs.setDouble('custo_fixo_dia', widget.numFn(_fixo.text));
    widget.prefs.setDouble('meta_km', widget.numFn(_mKm.text));
    widget.prefs.setDouble('meta_hora', widget.numFn(_mHora.text));
    widget.prefs.setDouble('meta_diaria_livre', widget.numFn(_mDia.text));
    widget.onSave();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Configurações do veículo salvas!'), backgroundColor: Color(0xFF059669)));
  }

  void _abrirLoja(String busca) {
    final u = Uri.https('lista.' + 'mercadolivre.com.br', '/$busca');
    abrirLinkExterno(context, u);
  }

  @override
  Widget build(BuildContext context) {
    final pg = widget.numFn(_pGas.text), pe = widget.numFn(_pEta.text), pd = widget.numFn(_pDie.text);
    final cg = widget.numFn(_cons.text);
    final ce = widget.numFn(_cEta.text) > 0 ? widget.numFn(_cEta.text) : (cg > 0 ? cg * 0.70 : 0.0);
    final cd = widget.numFn(_cDie.text);

    final opcoes = <MapEntry<String, double>>[];
    if (pg > 0 && cg > 0) opcoes.add(MapEntry('GASOLINA', pg / cg));
    if (pe > 0 && ce > 0) opcoes.add(MapEntry('ETANOL', pe / ce));
    if (pd > 0 && cd > 0) opcoes.add(MapEntry('DIESEL', pd / cd));

    String res = '';
    if (opcoes.length >= 2) {
      opcoes.sort((a, b) => a.value.compareTo(b.value));
      final melhor = opcoes.first;
      res = 'Compensa abastecer com ${melhor.key} (R\$ ${melhor.value.toStringAsFixed(2)}/km)';
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  const Text('Gastos do Veículo e Suas Metas', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: ['Gasolina', 'Etanol', 'Diesel'].map((t) {
                      final sel = _tipoComb == t;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: ChoiceChip(
                            label: Center(child: Text(t, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)),
                            selected: sel,
                            onSelected: (_) => _mudarComb(t),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _f(_comb, 'Preço litro $_tipoComb (R\$)')),
                    const SizedBox(width: 8),
                    Expanded(child: _f(_cons, 'Km que faz por litro')),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _f(_man, 'Manutenção por km (R\$)')),
                    const SizedBox(width: 8),
                    Expanded(child: _f(_fixo, 'Aluguel/Fixo por dia (R\$)')),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _f(_mKm, 'Mínimo por km (R\$)')),
                    const SizedBox(width: 8),
                    Expanded(child: _f(_mHora, 'Mínimo por hora (R\$)')),
                  ]),
                  const SizedBox(height: 8),
                  _f(_mDia, 'Quanto quer lucrar livre no dia (R\$)'),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                      onPressed: _salvar,
                      child: const Text('SALVAR DADOS DO VEÍCULO'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ExpansionTile(
              title: const Text('Qual combustível compensa mais?'),
              subtitle: const Text('Compare Gasolina, Etanol e Diesel', style: TextStyle(fontSize: 11, color: Colors.grey)),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(children: [Expanded(child: _f(_pGas, 'Preço Gasolina (R\$)')), const SizedBox(width: 8), Expanded(child: _f(_pEta, 'Preço Etanol (R\$)'))]),
                      const SizedBox(height: 8),
                      Row(children: [Expanded(child: _f(_pDie, 'Preço Diesel (R\$)')), const SizedBox(width: 8), Expanded(child: _f(_cDie, 'Km/L no Diesel'))]),
                      const SizedBox(height: 8),
                      _f(_cEta, 'Km/L no Etanol (opcional)'),
                      if (res.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(res, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669)))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.shopping_bag_outlined, color: Color(0xFF059669)),
              title: const Text('Acessórios Úteis para Motoristas'),
              subtitle: const Text('Links externos de lojas parceiras', style: TextStyle(fontSize: 11, color: Colors.grey)),
              children: [
                ListTile(
                  leading: const Icon(Icons.phone_android),
                  title: const Text('Suporte Veicular Magnético / Garra'),
                  subtitle: const Text('Ver ofertas recomendadas'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _abrirLoja('suporte-veicular-celular'),
                ),
                ListTile(
                  leading: const Icon(Icons.battery_charging_full),
                  title: const Text('Carregador Veicular Turbo'),
                  subtitle: const Text('Ver ofertas recomendadas'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _abrirLoja('carregador-veicular-turbo'),
                ),
                ListTile(
                  leading: const Icon(Icons.videocam_outlined),
                  title: const Text('Câmera Veicular de Segurança'),
                  subtitle: const Text('Ver ofertas recomendadas'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _abrirLoja('camera-veicular-dashcam'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const BannerAdBox(topo: false),
        ],
      ),
    );
  }

  Widget _f(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: l, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      );
}
class AbaFecharDia extends StatefulWidget {
  final SharedPreferences prefs;
  final double custoKm, fixoDia, metaDia;
  final double Function(String) numFn;
  final VoidCallback onReset;
  const AbaFecharDia({super.key, required this.prefs, required this.custoKm, required this.fixoDia, required this.metaDia, required this.numFn, required this.onReset});
  @override
  State<AbaFecharDia> createState() => _AbaFecharDiaState();
}

class _AbaFecharDiaState extends State<AbaFecharDia> {
  final _bruto = TextEditingController(), _km = TextEditingController(), _tempo = TextEditingController();

  @override
  void initState() {
    super.initState();
    final hoje = DateFormat('yyyy-MM-dd').format(DateTime.now());
    if ((widget.prefs.getString('dia_data') ?? '') == hoje) {
      final b = widget.prefs.getDouble('dia_bruto') ?? 0.0;
      final k = widget.prefs.getDouble('dia_km') ?? 0.0;
      final m = widget.prefs.getDouble('dia_min') ?? 0.0;
      if (b > 0) _bruto.text = b.toStringAsFixed(2);
      if (k > 0) _km.text = k.toStringAsFixed(1);
      if (m > 0) _tempo.text = formatMinutosParaHHMM(m);
    }
  }

  List<Map<String, dynamic>> _hist() {
    final s = widget.prefs.getString('hist_7') ?? '';
    if (s.isEmpty) return [];
    return (jsonDecode(s) as List).cast<Map<String, dynamic>>();
  }

  void _fechar(double b, double k, double lucro) {
    if (b <= 0) return;
    final h = _hist();
    final dt = DateFormat('dd/MM/yyyy').format(DateTime.now());
    h.removeWhere((e) => e['dt'] == dt);
    h.insert(0, {'dt': dt, 'b': b, 'k': k, 'l': lucro});
    if (h.length > 7) h.removeRange(7, h.length);
    widget.prefs.setString('hist_7', jsonEncode(h));
    widget.prefs.remove('dia_bruto');
    widget.prefs.remove('dia_km');
    widget.prefs.remove('dia_min');
    _bruto.clear();
    _km.clear();
    _tempo.clear();
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Resumo do dia salvo no histórico!'), backgroundColor: Color(0xFF059669)));
  }

  Future<void> _confirmarReset() async {
    final sim = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar tudo?'),
        content: const Text('Isso vai apagar todo o histórico, ganhos de hoje e dados do veículo, voltando à tela inicial.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apagar tudo'),
          ),
        ],
      ),
    );
    if (sim == true) {
      await widget.prefs.clear();
      _bruto.clear();
      _km.clear();
      _tempo.clear();
      widget.onReset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.numFn(_bruto.text), k = widget.numFn(_km.text);
    final gasto = (k * widget.custoKm) + (b > 0 ? widget.fixoDia : 0.0);
    final lucro = b - gasto;
    final prog = widget.metaDia > 0 ? (lucro / widget.metaDia).clamp(0.0, 1.0) : 0.0;
    final lista = _hist();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Meta de Lucro Livre no Dia', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('${(prog * 100).round()}% de R\$ ${widget.metaDia.toStringAsFixed(0)}', style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold)),
                  ]),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: prog, minHeight: 8, color: const Color(0xFF059669)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _f(_bruto, 'Tudo que você ganhou hoje (R\$)'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _f(_km, 'Total km hoje')),
                    const SizedBox(width: 8),
                    Expanded(child: _fTempo(_tempo, 'Tempo (H : Min)')),
                  ]),
                  const SizedBox(height: 14),
                  const Text('Seu Lucro Livre Hoje (Já descontando gastos)', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  Text('R\$ ${lucro.toStringAsFixed(2)}', style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: lucro >= 0 ? const Color(0xFF059669) : const Color(0xFFDC2626))),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                          onPressed: () => _fechar(b, k, lucro),
                          child: const Text('Salvar resumo do dia', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Share.share('Resumo Calc Km: Ganho total R\$ ${b.toStringAsFixed(2)} | Rodado: ${k.toStringAsFixed(1)} km | Lucro Livre: R\$ ${lucro.toStringAsFixed(2)}'),
                          child: const Text('Enviar resumo', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ...lista.map((e) => Card(
                child: ListTile(
                  title: Text('${e['dt']} • Lucro livre: R\$ ${(e['l'] as num).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('Ganho total: R\$ ${(e['b'] as num).toStringAsFixed(2)} • ${e['k']} km'),
                ),
              )),
          const SizedBox(height: 12),
          const BannerAdBox(topo: false),
          const SizedBox(height: 36),
          const Divider(),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _confirmarReset,
              icon: const Icon(Icons.delete_forever),
              label: const Text('APAGAR TUDO E RECOMEÇAR DO ZERO', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () {
              final u = Uri.https('lazaro94alves.' + 'github.io', '/calc-km-motorista/privacidade.html');
              abrirLinkExterno(context, u);
            },
            child: const Text('Política de Privacidade', style: TextStyle(fontSize: 12)),
          ),
          const Text(
            'Aviso: Os valores são estimativas baseadas nos dados digitados pelo motorista.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          const Text(
            'Criado por Lázaro Alves',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _f(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: l, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      );

  Widget _fTempo(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [HoraMinFormatter()],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: l,
          hintText: '__ : __',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}
