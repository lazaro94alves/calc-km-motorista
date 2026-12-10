import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:intl/intl.dart';

final ValueNotifier<bool> adsProntos = ValueNotifier<bool>(false);

class InterstitialHelper {
  static InterstitialAd? _ad;
  static bool _carregando = false;
  static DateTime? _ultimaExibicao;

  static void carregar() {
    if (!adsProntos.value || _ad != null || _carregando) return;
    _carregando = true;
    InterstitialAd.load(
      adUnitId: 'ca-app-pub-1196327630205054/5375803845',
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _carregando = false;
          _ad = ad;
        },
        onAdFailedToLoad: (_) {
          _carregando = false;
          _ad = null;
        },
      ),
    );
  }

  static void exibirEDepois(VoidCallback acao) {
    final agora = DateTime.now();
    final podeMostrar = _ultimaExibicao == null ||
        agora.difference(_ultimaExibicao!) > const Duration(seconds: 45);
    if (_ad != null && podeMostrar) {
      final adAtual = _ad!;
      _ad = null;
      _ultimaExibicao = agora;
      adAtual.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          carregar();
          acao();
        },
        onAdFailedToShowFullScreenContent: (ad, _) {
          ad.dispose();
          carregar();
          acao();
        },
      );
      adAtual.show();
    } else {
      carregar();
      acao();
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final prefs = await SharedPreferences.getInstance();
  runApp(CalcKmApp(prefs: prefs));
  Future.delayed(const Duration(milliseconds: 600), _iniciarAds);
}

void _iniciarAds() async {
  try {
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        if (await ConsentInformation.instance.isConsentFormAvailable()) {
          ConsentForm.loadAndShowConsentFormIfRequired((_) async {
            await MobileAds.instance.initialize();
            adsProntos.value = true;
            InterstitialHelper.carregar();
          });
        } else {
          await MobileAds.instance.initialize();
          adsProntos.value = true;
          InterstitialHelper.carregar();
        }
      },
      (_) async {
        await MobileAds.instance.initialize();
        adsProntos.value = true;
        InterstitialHelper.carregar();
      },
    );
  } catch (_) {
    adsProntos.value = true;
  }
}
Future<void> abrirLinkExterno(BuildContext context, Uri uri, String erroMsg) async {
  try {
    final intent = AndroidIntent(
      action: 'action_view',
      category: 'android.intent.category.BROWSABLE',
      data: uri.toString(),
    );
    await intent.launch();
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(erroMsg)),
      );
    }
  }
}

double parseNumSeguro(String s) {
  var t = s.trim().replaceAll(' ', '');
  if (t.isEmpty) return 0.0;
  if (t.contains(',') && t.contains('.')) {
    if (t.lastIndexOf(',') > t.lastIndexOf('.')) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else {
      t = t.replaceAll(',', '');
    }
  } else if (t.contains(',')) {
    t = t.replaceAll(',', '.');
  }
  final val = double.tryParse(t) ?? 0.0;
  return val.isFinite ? val : 0.0;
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
    if (digits.length > 4) digits = digits.substring(digits.length - 4);
    if (digits.isEmpty) {
      return const TextEditingValue(text: '', selection: TextSelection.collapsed(offset: 0));
    }
    final padded = digits.padLeft(4, '0');
    final formatted = '${padded.substring(0, 2)}h : ${padded.substring(2, 4)}m';
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

double parseTempoMinutos(String s) {
  final d = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.isEmpty) return 0.0;
  final padded = d.padLeft(4, '0');
  final h = int.tryParse(padded.substring(0, 2)) ?? 0;
  final m = int.tryParse(padded.substring(2, 4)) ?? 0;
  return (h * 60 + m).toDouble();
}

String formatMinutosParaHHMM(double minTotal) {
  if (minTotal <= 0) return '';
  final total = minTotal.round();
  final h = (total ~/ 60).clamp(0, 99).toString().padLeft(2, '0');
  final m = (total % 60).toString().padLeft(2, '0');
  return '${h}h : ${m}m';
}

class AppStrings {
  final String lang;
  const AppStrings(this.lang);

  bool get isEn => lang == 'en';
  bool get isEs => lang == 'es';
  String get moeda => isEn ? '\$' : (isEs ? '\$' : 'R\$');
  String get distUnit => isEn ? 'mi' : 'km';
  String get distCap => isEn ? 'Mi' : 'Km';
  String get volUnit => isEn ? 'gal' : 'L';
  String get dataFmt => isEn ? 'MM/dd/yyyy' : 'dd/MM/yyyy';

  String fmtMoney(double v) {
    final abs = v.isFinite ? v : 0.0;
    if (isEn || isEs) return '$moeda${abs.toStringAsFixed(2)}';
    return '$moeda ${abs.toStringAsFixed(2).replaceAll('.', ',')}';
  }
  String t(String k) {
    const pt = <String, String>{
      'bem_vindo': 'Bem-vindo ao Calc Km',
      'sub_bv': 'Cadastro rápido no aparelho. Sem senha e sem internet.',
      'digite_nome': 'Digite seu primeiro nome ou apelido',
      'erro_nome': 'Digite seu nome ou apelido.',
      'carro': 'Carro',
      'moto': 'Moto',
      'idioma': 'Idioma',
      'comecar': 'COMEÇAR AGORA',
      'ola': 'Olá',
      'gasto': 'Gasto',
      'aba_corrida': 'Corrida',
      'aba_veiculo': 'Veículo',
      'aba_fechar': 'Fechar Dia',
      'aviso_veiculo': 'Configure o combustível na aba Veículo para calcular o gasto real.',
      'corrida_app': 'Corrida de Aplicativo',
      'corrida_part': 'Corrida Particular',
      'quanto_ganhar': 'Quanto você vai ganhar na corrida',
      'quanto_lucrar': 'Quanto quer lucrar livre na corrida',
      'dist_busca': 'Km até o passageiro',
      'dist_viagem': 'Km até o destino',
      'tempo_corrida': 'Tempo da corrida (Horas : Minutos)',
      'abrir_maps': 'Abrir Google Maps para ver distância',
      'val_sugerido': 'Valor Sugerido para Cobrar do Passageiro',
      'somente_ida': 'Somente Ida',
      'ida_volta': 'Ida e Volta (15% desc. na volta)',
      'gasto_ida_volta': 'Gasto ida: {a} | Gasto ida e volta: {b}',
      'preencha_dados': 'Preencha os dados da corrida acima',
      'nao_compensa': 'NÃO COMPENSA (Prejuízo no gasto)',
      'lucrativa': 'CORRIDA LUCRATIVA (Acima do gasto)',
      'lucro_livre_corrida': 'Seu Lucro Livre Nesta Corrida',
      'ganho_dist': 'Ganho/Km',
      'ganho_hora': 'Ganho/Hora',
      'salvar_corrida': 'Salvar corrida nos ganhos de hoje',
      'corrida_salva': 'Corrida salva nos ganhos de hoje!',
      'corrida_salva_aviso': 'Corrida salva! Preencha seu combustível na aba Veículo para descontar o gasto.',
      'limpar_campos': 'Apagar campos / Nova corrida',
      'campos_limpos': 'Campos limpos.',
      'desfazer': 'Desfazer',
      'gastos_meta': 'Gastos do Veículo e Sua Meta Diária',
      'ativo_atual': 'Ativo',
      'gasolina': 'Gasolina',
      'etanol': 'Etanol',
      'diesel': 'Diesel',
      'gnv': 'GNV',
      'eletrico': 'Elétrico',
      'preco_gnv': 'Preço do m³ GNV',
      'preco_ele': 'Preço do kWh Elétrico',
      'preco_liq': 'Preço litro {c}',
      'cons_gnv': 'Km que faz por m³',
      'cons_ele': 'Km que faz por kWh',
      'cons_liq': 'Km que faz por litro',
      'fixo_dia': 'Aluguel/Fixo por dia',
      'meta_dia': 'Meta lucro livre dia',
      'salvar_veiculo': 'SALVAR DADOS DO VEÍCULO',
      'veiculo_salvo': 'Configurações do veículo salvas!',
      'qual_compensa': 'Qual combustível compensa mais?',
      'compare_comb': 'Compare Gasolina, Etanol e Diesel',
      'p_gas': 'Preço Gasolina',
      'c_gas': 'Km/L na Gasolina',
      'p_eta': 'Preço Etanol',
      'c_eta': 'Km/L no Etanol',
      'p_die': 'Preço Diesel',
      'c_die': 'Km/L no Diesel',
      'melhor_comb': 'Compensa abastecer com {c} ({v}/km)',
      'acessorios': 'Acessórios Úteis para Motoristas',
      'links_ext': 'Ofertas externas recomendadas',
      'suporte': 'Suporte Veicular Magnético / Garra',
      'carregador': 'Carregador Veicular Turbo',
      'camera': 'Câmera Veicular de Segurança',
      'ver_ofertas': 'Ver ofertas recomendadas',
      'meta_lucro_dia': 'Meta de Lucro Livre no Dia',
      'de': 'de',
      'ganhou_hoje': 'Tudo que você ganhou hoje',
      'total_dist_hoje': 'Total km hoje',
      'tempo_h_min': 'Tempo (H : Min)',
      'lucro_livre_hoje': 'Seu Lucro Livre Hoje (Já descontando gastos)',
      'media_hora': 'Média: {v}/hora',
      'salvar_resumo': 'Salvar resumo do dia',
      'enviar_resumo': 'Enviar resumo',
      'preencha_antes': 'Preencha os ganhos do dia antes de compartilhar.',
      'resumo_salvo': 'Resumo do dia salvo no histórico!',
      'hist_semana': 'Últimos 7 dias • Total livre: {v}',
      'apagar_tudo_btn': 'APAGAR TUDO E RECOMEÇAR DO ZERO',
      'apagar_titulo': 'Apagar tudo?',
      'apagar_msg': 'Isso vai apagar histórico, ganhos e dados do veículo, mantendo seu idioma e nome.',
      'cancelar': 'Cancelar',
      'apagar_confirmar': 'Apagar tudo',
      'privacidade': 'Política de Privacidade',
      'priv_anuncios': 'Privacidade de Anúncios',
      'aviso_legal': 'Aviso: Os valores são estimativas baseadas nos dados digitados pelo motorista.',
      'criado_por': 'Criado por Lázaro Alves',
      'sair_aviso': 'Pressione voltar novamente para sair',
      'link_copiado': 'Link copiado! Cole no seu navegador.',
      'share_msg': 'Resumo Calc Km: Ganho total {b} | Rodado: {k} km | Lucro livre: {l}',
    };

    const en = <String, String>{
      'bem_vindo': 'Welcome to Calc Km',
      'sub_bv': 'Quick setup on your device. No password and works offline.',
      'digite_nome': 'Enter your first name or nickname',
      'erro_nome': 'Please enter your name or nickname.',
      'carro': 'Car',
      'moto': 'Motorcycle',
      'idioma': 'Language',
      'comecar': 'START NOW',
      'ola': 'Hello',
      'gasto': 'Cost',
      'aba_corrida': 'Trip',
      'aba_veiculo': 'Vehicle',
      'aba_fechar': 'Close Day',
      'aviso_veiculo': 'Set up fuel cost in the Vehicle tab to calculate real expenses.',
      'corrida_app': 'Rideshare Trip',
      'corrida_part': 'Private Ride',
      'quanto_ganhar': 'Trip payout amount',
      'quanto_lucrar': 'Desired net profit for trip',
      'dist_busca': 'Miles to pickup',
      'dist_viagem': 'Miles to dropoff',
      'tempo_corrida': 'Trip duration (Hours : Mins)',
      'abrir_maps': 'Open Google Maps to check distance',
      'val_sugerido': 'Suggested Fare to Charge Passenger',
      'somente_ida': 'One Way',
      'ida_volta': 'Round Trip (15% return disc.)',
      'gasto_ida_volta': 'One-way cost: {a} | Round-trip cost: {b}',
      'preencha_dados': 'Enter the trip details above',
      'nao_compensa': 'NOT WORTH IT (Loss on fuel cost)',
      'lucrativa': 'PROFITABLE TRIP (Above cost)',
      'lucro_livre_corrida': 'Your Net Profit on This Trip',
      'ganho_dist': 'Earn/Mi',
      'ganho_hora': 'Earn/Hour',
      'salvar_corrida': 'Save trip to today\'s earnings',
      'corrida_salva': 'Trip saved to today\'s earnings!',
      'corrida_salva_aviso': 'Trip saved! Set fuel info in the Vehicle tab to deduct costs.',
      'limpar_campos': 'Clear fields / New trip',
      'campos_limpos': 'Fields cleared.',
      'desfazer': 'Undo',
      'gastos_meta': 'Vehicle Costs & Daily Goal',
      'ativo_atual': 'Active',
      'gasolina': 'Gasoline',
      'etanol': 'Ethanol',
      'diesel': 'Diesel',
      'gnv': 'CNG',
      'eletrico': 'Electric',
      'preco_gnv': 'Price per m³ CNG',
      'preco_ele': 'Price per kWh Electric',
      'preco_liq': 'Price per gal {c}',
      'cons_gnv': 'Miles per m³',
      'cons_ele': 'Miles per kWh',
      'cons_liq': 'Miles per gallon (MPG)',
      'fixo_dia': 'Daily rental/fixed cost',
      'meta_dia': 'Daily net profit goal',
      'salvar_veiculo': 'SAVE VEHICLE SETTINGS',
      'veiculo_salvo': 'Vehicle settings saved!',
      'qual_compensa': 'Which fuel is more cost-effective?',
      'compare_comb': 'Compare Gasoline, Ethanol and Diesel',
      'p_gas': 'Gasoline Price',
      'c_gas': 'Gasoline MPG',
      'p_eta': 'Ethanol Price',
      'c_eta': 'Ethanol MPG',
      'p_die': 'Diesel Price',
      'c_die': 'Diesel MPG',
      'melhor_comb': 'Best choice: {c} ({v}/mi)',
      'acessorios': 'Useful Accessories for Drivers',
      'links_ext': 'Recommended external offers',
      'suporte': 'Magnetic / Clamp Car Phone Mount',
      'carregador': 'Fast Car Charger',
      'camera': 'Car Dash Cam',
      'ver_ofertas': 'View recommended offers',
      'meta_lucro_dia': 'Daily Net Profit Goal',
      'de': 'of',
      'ganhou_hoje': 'Total earned today',
      'total_dist_hoje': 'Total miles today',
      'tempo_h_min': 'Time (H : Min)',
      'lucro_livre_hoje': 'Your Net Profit Today (After expenses)',
      'media_hora': 'Average: {v}/hour',
      'salvar_resumo': 'Save daily summary',
      'enviar_resumo': 'Share summary',
      'preencha_antes': 'Enter today\'s earnings before sharing.',
      'resumo_salvo': 'Daily summary saved to history!',
      'hist_semana': 'Last 7 days • Total net: {v}',
      'apagar_tudo_btn': 'RESET ALL DATA AND START OVER',
      'apagar_titulo': 'Reset everything?',
      'apagar_msg': 'This will delete history, earnings and vehicle data, keeping your language and name.',
      'cancelar': 'Cancel',
      'apagar_confirmar': 'Reset all',
      'privacidade': 'Privacy Policy',
      'priv_anuncios': 'Ad Privacy Settings',
      'aviso_legal': 'Notice: Values are estimates based on driver inputs.',
      'criado_por': 'Created by Lázaro Alves',
      'sair_aviso': 'Press back again to exit',
      'link_copiado': 'Link copied! Paste it in your browser.',
      'share_msg': 'Calc Km Summary: Gross {b} | Driven: {k} mi | Net profit: {l}',
    };
    const es = <String, String>{
      'bem_vindo': 'Bienvenido a Calc Km',
      'sub_bv': 'Registro rápido en tu dispositivo. Sin contraseña y sin internet.',
      'digite_nome': 'Escribe tu primer nombre o apodo',
      'erro_nome': 'Escribe tu nombre o apodo.',
      'carro': 'Auto',
      'moto': 'Moto',
      'idioma': 'Idioma',
      'comecar': 'COMENZAR AHORA',
      'ola': 'Hola',
      'gasto': 'Gasto',
      'aba_corrida': 'Viaje',
      'aba_veiculo': 'Vehículo',
      'aba_fechar': 'Cerrar Día',
      'aviso_veiculo': 'Configura el combustible en la pestaña Vehículo para calcular el gasto real.',
      'corrida_app': 'Viaje de Aplicación',
      'corrida_part': 'Viaje Particular',
      'quanto_ganhar': 'Cuánto vas a ganar en el viaje',
      'quanto_lucrar': 'Cuánto quieres ganar libre en el viaje',
      'dist_busca': 'Km hasta el pasajero',
      'dist_viagem': 'Km hasta el destino',
      'tempo_corrida': 'Tiempo del viaje (Horas : Minutos)',
      'abrir_maps': 'Abrir Google Maps para ver distancia',
      'val_sugerido': 'Valor Sugerido para Cobrar al Pasajero',
      'somente_ida': 'Solo Ida',
      'ida_volta': 'Ida y Vuelta (15% desc. vuelta)',
      'gasto_ida_volta': 'Gasto ida: {a} | Gasto ida y vuelta: {b}',
      'preencha_dados': 'Completa los datos del viaje arriba',
      'nao_compensa': 'NO CONVIENE (Pérdida en el gasto)',
      'lucrativa': 'VIAJE RENTABLE (Por encima del gasto)',
      'lucro_livre_corrida': 'Tu Ganancia Neta en Este Viaje',
      'ganho_dist': 'Ganancia/Km',
      'ganho_hora': 'Ganancia/Hora',
      'salvar_corrida': 'Guardar viaje en ganancias de hoy',
      'corrida_salva': '¡Viaje guardado en las ganancias de hoy!',
      'corrida_salva_aviso': '¡Viaje guardado! Configura tu combustible en Vehículo para descontar el gasto.',
      'limpar_campos': 'Borrar campos / Nuevo viaje',
      'campos_limpos': 'Campos borrados.',
      'desfazer': 'Deshacer',
      'gastos_meta': 'Gastos del Vehículo y Tu Meta Diaria',
      'ativo_atual': 'Activo',
      'gasolina': 'Gasolina',
      'etanol': 'Etanol',
      'diesel': 'Diésel',
      'gnv': 'GNC',
      'eletrico': 'Eléctrico',
      'preco_gnv': 'Precio del m³ GNC',
      'preco_ele': 'Precio del kWh Eléctrico',
      'preco_liq': 'Precio litro {c}',
      'cons_gnv': 'Km que rinde por m³',
      'cons_ele': 'Km que rinde por kWh',
      'cons_liq': 'Km que rinde por litro',
      'fixo_dia': 'Alquiler/Fijo por día',
      'meta_dia': 'Meta ganancia neta día',
      'salvar_veiculo': 'GUARDAR DATOS DEL VEHÍCULO',
      'veiculo_salvo': '¡Configuración del vehículo guardada!',
      'qual_compensa': '¿Qué combustible conviene más?',
      'compare_comb': 'Compara Gasolina, Etanol y Diésel',
      'p_gas': 'Precio Gasolina',
      'c_gas': 'Km/L en Gasolina',
      'p_eta': 'Precio Etanol',
      'c_eta': 'Km/L en Etanol',
      'p_die': 'Precio Diésel',
      'c_die': 'Km/L en Diésel',
      'melhor_comb': 'Conviene cargar {c} ({v}/km)',
      'acessorios': 'Accesorios Útiles para Conductores',
      'links_ext': 'Ofertas externas recomendadas',
      'suporte': 'Soporte Vehicular Magnético / Pinza',
      'carregador': 'Cargador Vehicular Turbo',
      'camera': 'Cámara Vehicular de Seguridad',
      'ver_ofertas': 'Ver ofertas recomendadas',
      'meta_lucro_dia': 'Meta de Ganancia Neta en el Día',
      'de': 'de',
      'ganhou_hoje': 'Todo lo que ganaste hoy',
      'total_dist_hoje': 'Total km hoy',
      'tempo_h_min': 'Tiempo (H : Min)',
      'lucro_livre_hoje': 'Tu Ganancia Neta Hoy (Descontando gastos)',
      'media_hora': 'Promedio: {v}/hora',
      'salvar_resumo': 'Guardar resumen del día',
      'enviar_resumo': 'Enviar resumen',
      'preencha_antes': 'Completa las ganancias del día antes de compartir.',
      'resumo_salvo': '¡Resumen del día guardado en el historial!',
      'hist_semana': 'Últimos 7 días • Total neto: {v}',
      'apagar_tudo_btn': 'BORRAR TODO Y EMPEZAR DE CERO',
      'apagar_titulo': '¿Borrar todo?',
      'apagar_msg': 'Esto borrará historial, ganancias y datos del vehículo, manteniendo tu idioma y nombre.',
      'cancelar': 'Cancelar',
      'apagar_confirmar': 'Borrar todo',
      'privacidade': 'Política de Privacidad',
      'priv_anuncios': 'Privacidad de Anuncios',
      'aviso_legal': 'Aviso: Los valores son estimaciones basadas en los datos ingresados por el conductor.',
      'criado_por': 'Creado por Lázaro Alves',
      'sair_aviso': 'Presiona atrás nuevamente para salir',
      'link_copiado': '¡Enlace copiado! Pégalo en tu navegador.',
      'share_msg': 'Resumen Calc Km: Ganancia total {b} | Recorrido: {k} km | Ganancia neta: {l}',
    };

    final map = isEn ? en : (isEs ? es : pt);
    return map[k] ?? pt[k] ?? k;
  }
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
  late String _lang;

  @override
  void initState() {
    super.initState();
    _escuro = widget.prefs.getBool('modo_escuro') ?? false;
    _lang = widget.prefs.getString('app_lang') ?? 'pt';
    _ok = widget.prefs.getBool('setup_ok') ?? false;
  }

  void _mudarLang(String l) {
    setState(() => _lang = l);
    widget.prefs.setString('app_lang', l);
  }

  @override
  Widget build(BuildContext context) {
    const verde = Color(0xFF059669);
    final str = AppStrings(_lang);
    final overlay = _escuro ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: MaterialApp(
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
                str: str,
                escuro: _escuro,
                onTema: () {
                  setState(() => _escuro = !_escuro);
                  widget.prefs.setBool('modo_escuro', _escuro);
                },
                onReset: () => setState(() => _ok = false),
              )
            : TelaBoasVindas(
                prefs: widget.prefs,
                str: str,
                langAtual: _lang,
                onLang: _mudarLang,
                onOk: () => setState(() => _ok = true),
              ),
      ),
    );
  }
}

class TelaBoasVindas extends StatefulWidget {
  final SharedPreferences prefs;
  final AppStrings str;
  final String langAtual;
  final ValueChanged<String> onLang;
  final VoidCallback onOk;
  const TelaBoasVindas({
    super.key,
    required this.prefs,
    required this.str,
    required this.langAtual,
    required this.onLang,
    required this.onOk,
  });
  @override
  State<TelaBoasVindas> createState() => _TelaBoasVindasState();
}

class _TelaBoasVindasState extends State<TelaBoasVindas> {
  late final TextEditingController _nome;
  String _veiculo = 'Carro';

  @override
  void initState() {
    super.initState();
    final salvo = (widget.prefs.getString('user_nome') ?? '').trim();
    _nome = TextEditingController(text: salvo);
    _veiculo = widget.prefs.getString('user_veiculo') ?? 'Carro';
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final nomeLimpo = _nome.text.trim();
    if (nomeLimpo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.str.t('erro_nome'))),
      );
      return;
    }
    await widget.prefs.setString('user_nome', nomeLimpo);
    await widget.prefs.setString('user_veiculo', _veiculo);
    await widget.prefs.setBool('setup_ok', true);
    widget.onOk();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final idiomas = <Map<String, String>>[
      {'code': 'pt', 'flag': '🇧🇷', 'label': 'Português'},
      {'code': 'en', 'flag': '🇺🇸', 'label': 'Inglês'},
      {'code': 'es', 'flag': '🇪🇸', 'label': 'Espanhol'},
    ];

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  children: [
                    const Icon(Icons.speed_rounded, size: 60, color: Color(0xFF059669)),
                    const SizedBox(height: 8),
                    Text(
                      s.t('bem_vindo'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.t('sub_bv'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _nome,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: s.t('digite_nome'),
                        prefixIcon: const Icon(Icons.person_outline),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: ['Carro', 'Moto'].map((v) {
                        final sel = _veiculo == v;
                        final labelV = v == 'Carro' ? s.t('carro') : s.t('moto');
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: v == 'Carro' ? 6 : 0, left: v == 'Moto' ? 6 : 0),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => setState(() => _veiculo = v),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: sel ? const Color(0xFF059669).withOpacity(0.15) : null,
                                  border: Border.all(color: sel ? const Color(0xFF059669) : Colors.grey, width: 2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  children: [
                                    Icon(v == 'Carro' ? Icons.directions_car : Icons.two_wheeler, size: 28, color: sel ? const Color(0xFF059669) : Colors.grey),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(labelV, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: sel ? const Color(0xFF059669) : Colors.grey)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        s.t('idioma'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...idiomas.map((item) {
                      final code = item['code']!;
                      final sel = widget.langAtual == code;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => widget.onLang(code),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                            decoration: BoxDecoration(
                              color: sel ? const Color(0xFF059669).withOpacity(0.15) : null,
                              border: Border.all(color: sel ? const Color(0xFF059669) : Colors.grey, width: sel ? 2 : 1.3),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(item['flag']!, style: const TextStyle(fontSize: 21)),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      item['label']!,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: sel ? const Color(0xFF059669) : null,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                        ),
                        onPressed: _salvar,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(s.t('comecar'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BannerAdBox extends StatefulWidget {
  const BannerAdBox({super.key});
  @override
  State<BannerAdBox> createState() => _BannerAdBoxState();
}

class _BannerAdBoxState extends State<BannerAdBox> {
  BannerAd? _ad;
  bool _ok = false;
  int _tentativas = 0;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    adsProntos.addListener(_onAdsReady);
  }

  void _onAdsReady() {
    if (adsProntos.value && _ad == null && mounted) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (adsProntos.value && _ad == null) _load();
  }

  Future<void> _load() async {
    if (_tentativas >= 5) return;
    _tentativas++;
    try {
      final w = MediaQuery.of(context).size.width.truncate().clamp(320, 480);
      final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(w);
      if (size == null) return;
      late final BannerAd banner;
      banner = BannerAd(
        adUnitId: 'ca-app-pub-1196327630205054/4838010548',
        size: size,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            if (mounted) setState(() { _ad = banner; _ok = true; });
          },
          onAdFailedToLoad: (a, _) {
            a.dispose();
            _retry?.cancel();
            final espera = _tentativas <= 1 ? 5 : (_tentativas == 2 ? 15 : 60);
            _retry = Timer(Duration(seconds: espera), () {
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
    adsProntos.removeListener(_onAdsReady);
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
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.25)))),
      child: SizedBox(width: _ad!.size.width.toDouble(), height: _ad!.size.height.toDouble(), child: AdWidget(ad: _ad!)),
    );
  }
}

class TelaPrincipal extends StatefulWidget {
  final SharedPreferences prefs;
  final AppStrings str;
  final bool escuro;
  final VoidCallback onTema;
  final VoidCallback onReset;
  const TelaPrincipal({
    super.key,
    required this.prefs,
    required this.str,
    required this.escuro,
    required this.onTema,
    required this.onReset,
  });
  @override
  State<TelaPrincipal> createState() => _TelaPrincipalState();
}

class _TelaPrincipalState extends State<TelaPrincipal> {
  int _aba = 0;
  DateTime? _ultimoBack;

  double get _custoKm {
    final p = widget.prefs.getDouble('preco_comb') ?? 0.0;
    final c = widget.prefs.getDouble('consumo_km_l') ?? 0.0;
    if (c <= 0) return 0.0;
    final val = p / c;
    return val.isFinite ? val.clamp(0.0, 99999.99) : 0.0;
  }

  void _addDia(double v, double km, double min) {
    widget.prefs.setDouble('dia_bruto', (widget.prefs.getDouble('dia_bruto') ?? 0.0) + v);
    widget.prefs.setDouble('dia_km', (widget.prefs.getDouble('dia_km') ?? 0.0) + km);
    widget.prefs.setDouble('dia_min', (widget.prefs.getDouble('dia_min') ?? 0.0) + min);
    final aviso = _custoKm <= 0 ? widget.str.t('corrida_salva_aviso') : widget.str.t('corrida_salva');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(aviso), backgroundColor: const Color(0xFF059669)),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final nome = (widget.prefs.getString('user_nome') ?? 'Motorista').trim();
    final veiculoSalvo = widget.prefs.getString('user_veiculo') ?? 'Carro';
    final veiculoLabel = veiculoSalvo == 'Moto' ? s.t('moto') : s.t('carro');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_aba != 0) {
          setState(() => _aba = 0);
          return;
        }
        final agora = DateTime.now();
        if (_ultimoBack == null || agora.difference(_ultimoBack!) > const Duration(seconds: 2)) {
          _ultimoBack = agora;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.t('sair_aviso')), duration: const Duration(seconds: 2)),
          );
        } else {
          SystemNavigator.pop();
        }
      },
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    const BannerAdBox(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.speed_rounded, color: Color(0xFF059669), size: 28),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(() => _aba = 1),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Calc Km', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                  Text(
                                    '${s.t('ola')}, $nome • $veiculoLabel (${s.t('gasto')}: ${s.fmtMoney(_custoKm)}/${s.distUnit})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                  ),
                                ],
                              ),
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
                            str: s,
                            custoKm: _custoKm,
                            onIrVeiculo: () => setState(() => _aba = 1),
                            onAdd: _addDia,
                          ),
                          AbaVeiculo(prefs: widget.prefs, str: s, onSave: () => setState(() {})),
                          AbaFecharDia(
                            prefs: widget.prefs,
                            str: s,
                            custoKm: _custoKm,
                            fixoDia: widget.prefs.getDouble('custo_fixo_dia') ?? 0.0,
                            metaDia: widget.prefs.getDouble('meta_diaria_livre') ?? 0.0,
                            brutoAtual: widget.prefs.getDouble('dia_bruto') ?? 0.0,
                            kmAtual: widget.prefs.getDouble('dia_km') ?? 0.0,
                            minAtual: widget.prefs.getDouble('dia_min') ?? 0.0,
                            onSyncChanged: () => setState(() {}),
                            onReset: widget.onReset,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _aba,
            onDestinationSelected: (i) {
              FocusScope.of(context).unfocus();
              setState(() => _aba = i);
            },
            destinations: [
              NavigationDestination(icon: const Icon(Icons.calculate_outlined), selectedIcon: const Icon(Icons.calculate), label: s.t('aba_corrida')),
              NavigationDestination(icon: const Icon(Icons.directions_car_outlined), selectedIcon: const Icon(Icons.directions_car), label: s.t('aba_veiculo')),
              NavigationDestination(icon: const Icon(Icons.account_balance_wallet_outlined), selectedIcon: const Icon(Icons.account_balance_wallet), label: s.t('aba_fechar')),
            ],
          ),
        ),
      ),
    );
  }
}
class AbaCorrida extends StatefulWidget {
  final AppStrings str;
  final double custoKm;
  final VoidCallback onIrVeiculo;
  final void Function(double, double, double) onAdd;
  const AbaCorrida({
    super.key,
    required this.str,
    required this.custoKm,
    required this.onIrVeiculo,
    required this.onAdd,
  });
  @override
  State<AbaCorrida> createState() => _AbaCorridaState();
}

class _AbaCorridaState extends State<AbaCorrida> {
  final _val = TextEditingController();
  final _busca = TextEditingController();
  final _viagem = TextEditingController();
  final _tempo = TextEditingController();
  final _lucroPart = TextEditingController();
  bool _part = false;

  @override
  void dispose() {
    _val.dispose();
    _busca.dispose();
    _viagem.dispose();
    _tempo.dispose();
    _lucroPart.dispose();
    super.dispose();
  }

  void _abrirMaps() {
    abrirLinkExterno(
      context,
      Uri.parse('geo:0,0?q='),
      widget.str.t('link_copiado'),
    );
  }

  void _limparComDesfazer() {
    final bVal = _val.text;
    final bBusca = _busca.text;
    final bViagem = _viagem.text;
    final bTempo = _tempo.text;
    final bPart = _lucroPart.text;
    if (bVal.isEmpty && bBusca.isEmpty && bViagem.isEmpty && bTempo.isEmpty && bPart.isEmpty) return;

    _val.clear();
    _busca.clear();
    _viagem.clear();
    _tempo.clear();
    _lucroPart.clear();
    setState(() {});

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(widget.str.t('campos_limpos')),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: widget.str.t('desfazer'),
          onPressed: () {
            if (!mounted) return;
            _val.text = bVal;
            _busca.text = bBusca;
            _viagem.text = bViagem;
            _tempo.text = bTempo;
            _lucroPart.text = bPart;
            setState(() {});
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final v = parseNumSeguro(_val.text);
    final km = parseNumSeguro(_busca.text) + parseNumSeguro(_viagem.text);
    final m = parseTempoMinutos(_tempo.text);
    final custo = km * widget.custoKm;
    final lucro = v - custo;
    final rKm = km > 0 ? (v / km).clamp(0.0, 99999.99) : 0.0;
    final rHora = m > 0 ? (v / (m / 60.0)).clamp(0.0, 99999.99) : 0.0;
    final desejoPart = parseNumSeguro(_lucroPart.text);
    final partida = custo + desejoPart;
    final tem = v > 0 && km > 0;

    Color cor = Colors.grey;
    String msg = s.t('preencha_dados');
    if (tem) {
      if (lucro <= 0) {
        cor = const Color(0xFFDC2626);
        msg = s.t('nao_compensa');
      } else {
        cor = const Color(0xFF059669);
        msg = s.t('lucrativa');
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.custoKm <= 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: widget.onIrVeiculo,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withOpacity(0.18),
                    border: Border.all(color: Colors.amber.shade700),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.amber.shade800, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.t('aviso_veiculo'),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('corrida_app'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)))),
                  selected: !_part,
                  onSelected: (_) => setState(() => _part = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('corrida_part'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)))),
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
                    _campo(_val, '${s.t('quanto_ganhar')} (${s.moeda})'),
                    const SizedBox(height: 8),
                  ] else ...[
                    _campo(_lucroPart, '${s.t('quanto_lucrar')} (${s.moeda})'),
                    const SizedBox(height: 8),
                  ],
                  Row(children: [
                    Expanded(child: _campo(_busca, s.t('dist_busca'))),
                    const SizedBox(width: 8),
                    Expanded(child: _campo(_viagem, s.t('dist_viagem'))),
                  ]),
                  if (!_part) ...[
                    const SizedBox(height: 8),
                    _campoTempo(_tempo, s.t('tempo_corrida')),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _abrirMaps,
                      icon: const Icon(Icons.gps_fixed, size: 21),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(s.t('abrir_maps'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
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
                    Text(s.t('val_sugerido'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${s.t('somente_ida')}: ${s.fmtMoney(partida)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${s.t('ida_volta')}: ${s.fmtMoney(partida * 1.85)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t('gasto_ida_volta').replaceAll('{a}', s.fmtMoney(custo)).replaceAll('{b}', s.fmtMoney(custo * 2)),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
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
                      decoration: BoxDecoration(color: cor.withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
                      child: Center(child: Text(msg, textAlign: TextAlign.center, style: TextStyle(color: cor, fontWeight: FontWeight.bold, fontSize: 13))),
                    ),
                    const SizedBox(height: 12),
                    Text(s.t('lucro_livre_corrida'), style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(s.fmtMoney(lucro), style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: cor)),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceAround,
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Text('${s.t('ganho_dist')}: ${s.fmtMoney(rKm)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        Text('${s.t('ganho_hora')}: ${s.fmtMoney(rHora)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        Text('${s.t('gasto')}: ${s.fmtMoney(custo)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                    if (tem) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () {
                            widget.onAdd(v, km, m);
                            _val.clear();
                            _busca.clear();
                            _viagem.clear();
                            _tempo.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.add_task),
                          label: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('salvar_corrida'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          TextButton.icon(
            onPressed: _limparComDesfazer,
            icon: const Icon(Icons.refresh),
            label: Text(s.t('limpar_campos'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _campo(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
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
          hintText: '00h : 00m',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}
class AbaVeiculo extends StatefulWidget {
  final SharedPreferences prefs;
  final AppStrings str;
  final VoidCallback onSave;
  const AbaVeiculo({super.key, required this.prefs, required this.str, required this.onSave});
  @override
  State<AbaVeiculo> createState() => _AbaVeiculoState();
}

class _AbaVeiculoState extends State<AbaVeiculo> {
  late final TextEditingController _comb, _cons, _fixo, _mDia;
  final _pGas = TextEditingController(), _pEta = TextEditingController(), _pDie = TextEditingController();
  final _cGas = TextEditingController(), _cEta = TextEditingController(), _cDie = TextEditingController();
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
    _fixo = TextEditingController(text: _txt('custo_fixo_dia', 2));
    _mDia = TextEditingController(text: _txt('meta_diaria_livre', 2));
  }

  @override
  void dispose() {
    _comb.dispose();
    _cons.dispose();
    _fixo.dispose();
    _mDia.dispose();
    _pGas.dispose();
    _pEta.dispose();
    _pDie.dispose();
    _cGas.dispose();
    _cEta.dispose();
    _cDie.dispose();
    super.dispose();
  }

  String _nomeComb(String key) {
    final s = widget.str;
    switch (key) {
      case 'Etanol':
        return s.t('etanol');
      case 'Diesel':
        return s.t('diesel');
      case 'GNV':
        return s.t('gnv');
      case 'Elétrico':
        return s.t('eletrico');
      default:
        return s.t('gasolina');
    }
  }

  String get _labelPreco {
    final s = widget.str;
    if (_tipoComb == 'GNV') return '${s.t('preco_gnv')} (${s.moeda})';
    if (_tipoComb == 'Elétrico') return '${s.t('preco_ele')} (${s.moeda})';
    return '${s.t('preco_liq').replaceAll('{c}', _nomeComb(_tipoComb))} (${s.moeda})';
  }

  String get _labelConsumo {
    final s = widget.str;
    if (_tipoComb == 'GNV') return s.t('cons_gnv');
    if (_tipoComb == 'Elétrico') return s.t('cons_ele');
    return s.t('cons_liq');
  }

  void _salvar() {
    FocusScope.of(context).unfocus();
    widget.prefs.setString('tipo_comb', _tipoComb);
    widget.prefs.setDouble('preco_comb', parseNumSeguro(_comb.text));
    widget.prefs.setDouble('consumo_km_l', parseNumSeguro(_cons.text));
    widget.prefs.setDouble('custo_fixo_dia', parseNumSeguro(_fixo.text));
    widget.prefs.setDouble('meta_diaria_livre', parseNumSeguro(_mDia.text));
    widget.onSave();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(widget.str.t('veiculo_salvo')), backgroundColor: const Color(0xFF059669)),
    );
  }

  void _abrirLoja(String buscaBr, String buscaGlobal) {
    final s = widget.str;
    final host = s.lang == 'pt'
        ? ['lista', 'mercadolivre', 'com', 'br'].join('.')
        : ['www', 'amazon', 'com'].join('.');
    final uri = s.lang == 'pt'
        ? Uri.https(host, '/$buscaBr')
        : Uri.https(host, '/s', {'k': buscaGlobal});
    abrirLinkExterno(context, uri, s.t('link_copiado'));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final pg = parseNumSeguro(_pGas.text);
    final pe = parseNumSeguro(_pEta.text);
    final pd = parseNumSeguro(_pDie.text);
    final cg = parseNumSeguro(_cGas.text) > 0
        ? parseNumSeguro(_cGas.text)
        : (_tipoComb == 'Gasolina' ? parseNumSeguro(_cons.text) : 0.0);
    final ce = parseNumSeguro(_cEta.text) > 0 ? parseNumSeguro(_cEta.text) : (cg > 0 ? cg * 0.70 : 0.0);
    final cd = parseNumSeguro(_cDie.text);

    final opcoes = <MapEntry<String, double>>[];
    if (pg > 0 && cg > 0) opcoes.add(MapEntry(s.t('gasolina').toUpperCase(), pg / cg));
    if (pe > 0 && ce > 0) opcoes.add(MapEntry(s.t('etanol').toUpperCase(), pe / ce));
    if (pd > 0 && cd > 0) opcoes.add(MapEntry(s.t('diesel').toUpperCase(), pd / cd));

    String res = '';
    if (opcoes.length >= 2) {
      opcoes.sort((a, b) => a.value.compareTo(b.value));
      final melhor = opcoes.first;
      res = s.t('melhor_comb').replaceAll('{c}', melhor.key).replaceAll('{v}', s.fmtMoney(melhor.value));
    }

    final pSalvo = widget.prefs.getDouble('preco_comb') ?? 0.0;
    final cSalvo = widget.prefs.getDouble('consumo_km_l') ?? 0.0;
    final tSalvo = widget.prefs.getString('tipo_comb') ?? 'Gasolina';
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
                  Text(s.t('gastos_meta'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (pSalvo > 0 && cSalvo > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${s.t('ativo_atual')}: ${_nomeComb(tSalvo)} • ${s.fmtMoney(pSalvo)} • ${cSalvo.toStringAsFixed(1)} (${s.fmtMoney(pSalvo / cSalvo)}/${s.distUnit})',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF059669), fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: ['Gasolina', 'Etanol', 'Diesel', 'GNV', 'Elétrico'].map((t) {
                      final sel = _tipoComb == t;
                      return ChoiceChip(
                        label: Text(_nomeComb(t), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        selected: sel,
                        onSelected: (_) {
                          setState(() {
                            if (_tipoComb != t) {
                              _tipoComb = t;
                              _comb.clear();
                              _cons.clear();
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _f(_comb, _labelPreco)),
                    const SizedBox(width: 8),
                    Expanded(child: _f(_cons, _labelConsumo)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _f(_fixo, '${s.t('fixo_dia')} (${s.moeda})')),
                    const SizedBox(width: 8),
                    Expanded(child: _f(_mDia, '${s.t('meta_dia')} (${s.moeda})')),
                  ]),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: _salvar,
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('salvar_veiculo'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ExpansionTile(
              title: Text(s.t('qual_compensa'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: Text(s.t('compare_comb'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(children: [Expanded(child: _f(_pGas, '${s.t('p_gas')} (${s.moeda})')), const SizedBox(width: 8), Expanded(child: _f(_cGas, s.t('c_gas')))]),
                      const SizedBox(height: 8),
                      Row(children: [Expanded(child: _f(_pEta, '${s.t('p_eta')} (${s.moeda})')), const SizedBox(width: 8), Expanded(child: _f(_cEta, s.t('c_eta')))]),
                      const SizedBox(height: 8),
                      Row(children: [Expanded(child: _f(_pDie, '${s.t('p_die')} (${s.moeda})')), const SizedBox(width: 8), Expanded(child: _f(_cDie, s.t('c_die')))]),
                      if (res.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(res, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                        ),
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
              title: Text(s.t('acessorios'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: Text(s.t('links_ext'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
              children: [
                ListTile(
                  leading: const Icon(Icons.phone_android),
                  title: Text(s.t('suporte'), style: const TextStyle(fontSize: 13)),
                  subtitle: Text(s.t('ver_ofertas'), style: const TextStyle(fontSize: 11)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _abrirLoja('suporte-veicular-celular', 'car phone mount holder'),
                ),
                ListTile(
                  leading: const Icon(Icons.battery_charging_full),
                  title: Text(s.t('carregador'), style: const TextStyle(fontSize: 13)),
                  subtitle: Text(s.t('ver_ofertas'), style: const TextStyle(fontSize: 11)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _abrirLoja('carregador-veicular-turbo', 'fast car phone charger'),
                ),
                ListTile(
                  leading: const Icon(Icons.videocam_outlined),
                  title: Text(s.t('camera'), style: const TextStyle(fontSize: 13)),
                  subtitle: Text(s.t('ver_ofertas'), style: const TextStyle(fontSize: 11)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _abrirLoja('camera-veicular-dashcam', 'car dash cam camera'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _f(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: l, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      );
}
class AbaFecharDia extends StatefulWidget {
  final SharedPreferences prefs;
  final AppStrings str;
  final double custoKm, fixoDia, metaDia;
  final double brutoAtual, kmAtual, minAtual;
  final VoidCallback onSyncChanged;
  final VoidCallback onReset;
  const AbaFecharDia({
    super.key,
    required this.prefs,
    required this.str,
    required this.custoKm,
    required this.fixoDia,
    required this.metaDia,
    required this.brutoAtual,
    required this.kmAtual,
    required this.minAtual,
    required this.onSyncChanged,
    required this.onReset,
  });
  @override
  State<AbaFecharDia> createState() => _AbaFecharDiaState();
}

class _AbaFecharDiaState extends State<AbaFecharDia> {
  final _bruto = TextEditingController();
  final _km = TextEditingController();
  final _tempo = TextEditingController();

  @override
  void initState() {
    super.initState();
    _sincronizarCampos();
  }

  @override
  void didUpdateWidget(covariant AbaFecharDia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brutoAtual != widget.brutoAtual ||
        oldWidget.kmAtual != widget.kmAtual ||
        oldWidget.minAtual != widget.minAtual) {
      _sincronizarCampos();
    }
  }

  void _sincronizarCampos() {
    _bruto.text = widget.brutoAtual > 0 ? widget.brutoAtual.toStringAsFixed(2) : '';
    _km.text = widget.kmAtual > 0 ? widget.kmAtual.toStringAsFixed(1) : '';
    _tempo.text = widget.minAtual > 0 ? formatMinutosParaHHMM(widget.minAtual) : '';
  }

  @override
  void dispose() {
    _bruto.dispose();
    _km.dispose();
    _tempo.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _hist() {
    try {
      final s = widget.prefs.getString('hist_7') ?? '';
      if (s.isEmpty) return [];
      return (jsonDecode(s) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  Future<void> _fechar(double b, double k, double m, double lucro) async {
    if (b <= 0) return;
    final h = _hist();
    final dt = DateFormat(widget.str.dataFmt).format(DateTime.now());
    final idx = h.indexWhere((e) => e['dt'] == dt);
    if (idx >= 0) {
      final antB = (h[idx]['b'] as num).toDouble();
      final antK = (h[idx]['k'] as num).toDouble();
      final antL = (h[idx]['l'] as num).toDouble();
      final antM = ((h[idx]['m'] ?? 0) as num).toDouble();
      h[idx] = {'dt': dt, 'b': antB + b, 'k': antK + k, 'l': antL + lucro, 'm': antM + m};
    } else {
      h.insert(0, {'dt': dt, 'b': b, 'k': k, 'l': lucro, 'm': m});
    }
    if (h.length > 7) h.removeRange(7, h.length);
    await widget.prefs.setString('hist_7', jsonEncode(h));
    await widget.prefs.remove('dia_bruto');
    await widget.prefs.remove('dia_km');
    await widget.prefs.remove('dia_min');
    _bruto.clear();
    _km.clear();
    _tempo.clear();
    widget.onSyncChanged();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(widget.str.t('resumo_salvo')), backgroundColor: const Color(0xFF059669)),
    );
  }

  Future<void> _excluirItemHist(int index) async {
    final h = _hist();
    if (index >= 0 && index < h.length) {
      h.removeAt(index);
      await widget.prefs.setString('hist_7', jsonEncode(h));
      if (mounted) setState(() {});
    }
  }

  Future<void> _confirmarReset() async {
    final s = widget.str;
    final sim = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('apagar_titulo')),
        content: Text(s.t('apagar_msg')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.t('cancelar'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('apagar_confirmar')),
          ),
        ],
      ),
    );
    if (sim == true) {
      final langSalvo = widget.prefs.getString('app_lang') ?? 'pt';
      final nomeSalvo = (widget.prefs.getString('user_nome') ?? '').trim();
      final escuroSalvo = widget.prefs.getBool('modo_escuro') ?? false;
      await widget.prefs.clear();
      await widget.prefs.setString('app_lang', langSalvo);
      await widget.prefs.setString('user_nome', nomeSalvo);
      await widget.prefs.setBool('modo_escuro', escuroSalvo);
      await widget.prefs.setBool('setup_ok', false);
      _bruto.clear();
      _km.clear();
      _tempo.clear();
      widget.onReset();
    }
  }
  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final b = parseNumSeguro(_bruto.text);
    final k = parseNumSeguro(_km.text);
    final m = parseTempoMinutos(_tempo.text);
    final gasto = (k * widget.custoKm) + (b > 0 ? widget.fixoDia : 0.0);
    final lucro = b - gasto;
    final mediaHora = m > 0 ? (lucro / (m / 60.0)).clamp(-99999.99, 99999.99) : 0.0;
    final prog = widget.metaDia > 0 ? (lucro / widget.metaDia).clamp(0.0, 1.0) : 0.0;
    final lista = _hist();
    final totalSemana = lista.fold<double>(0.0, (acc, e) => acc + ((e['l'] ?? 0) as num).toDouble());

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
                    Flexible(child: Text(s.t('meta_lucro_dia'), style: const TextStyle(fontWeight: FontWeight.bold))),
                    Text('${(prog * 100).round()}% ${s.t('de')} ${s.fmtMoney(widget.metaDia)}', style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold)),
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
                  _f(_bruto, '${s.t('ganhou_hoje')} (${s.moeda})'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _f(_km, s.t('total_dist_hoje'))),
                    const SizedBox(width: 8),
                    Expanded(child: _fTempo(_tempo, s.t('tempo_h_min'))),
                  ]),
                  const SizedBox(height: 14),
                  Text(s.t('lucro_livre_hoje'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(s.fmtMoney(lucro), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                  ),
                  if (m > 0 && b > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      s.t('media_hora').replaceAll('{v}', s.fmtMoney(mediaHora)),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF059669)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                          ),
                          onPressed: () {
                            if (b <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('preencha_antes'))));
                              return;
                            }
                            InterstitialHelper.exibirEDepois(() => _fechar(b, k, m, lucro));
                          },
                          child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('salvar_resumo'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                          ),
                          onPressed: () {
                            if (b <= 0 && k <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('preencha_antes'))));
                              return;
                            }
                            final msg = s.t('share_msg')
                                .replaceAll('{b}', s.fmtMoney(b))
                                .replaceAll('{k}', k.toStringAsFixed(1))
                                .replaceAll('{l}', s.fmtMoney(lucro));
                            InterstitialHelper.exibirEDepois(() => Share.share(msg));
                          },
                          child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('enviar_resumo'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (lista.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                s.t('hist_semana').replaceAll('{v}', s.fmtMoney(totalSemana)),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF059669)),
              ),
            ),
            ...List.generate(lista.length, (i) {
              final e = lista[i];
              return Card(
                child: ListTile(
                  title: Text(
                    '${e['dt']} • ${s.fmtMoney(((e['l'] ?? 0) as num).toDouble())}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: Text('${s.fmtMoney(((e['b'] ?? 0) as num).toDouble())} • ${e['k']} ${s.distUnit}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.grey),
                    onPressed: () => _excluirItemHist(i),
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 28),
          const Divider(),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _confirmarReset,
              icon: const Icon(Icons.delete_forever),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(s.t('apagar_tudo_btn'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () {
              final host = ['lazaro94alves', 'github', 'io'].join('.');
              final u = Uri.https(host, '/calc-km-motorista/privacidade.html');
              abrirLinkExterno(context, u, s.t('link_copiado'));
            },
            child: Text(s.t('privacidade'), style: const TextStyle(fontSize: 13)),
          ),
          FutureBuilder<PrivacyOptionsRequirementStatus>(
            future: ConsentInformation.instance.getPrivacyOptionsRequirementStatus(),
            builder: (context, snap) {
              if (snap.data != PrivacyOptionsRequirementStatus.required) return const SizedBox.shrink();
              return TextButton(
                onPressed: () => ConsentForm.showPrivacyOptionsForm((_) {}),
                child: Text(s.t('priv_anuncios'), style: const TextStyle(fontSize: 13)),
              );
            },
          ),
          Text(
            s.t('aviso_legal'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 6),
          Text(
            s.t('criado_por'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _f(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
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
          hintText: '00h : 00m',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}
