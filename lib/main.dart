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
final ValueNotifier<int> retryBannerTick = ValueNotifier<int>(0);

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
    var executou = false;
    void rodarUmaVez() {
      if (!executou) {
        executou = true;
        acao();
      }
    }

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
          rodarUmaVez();
        },
        onAdFailedToShowFullScreenContent: (ad, _) {
          ad.dispose();
          carregar();
          rodarUmaVez();
        },
      );
      adAtual.show();
    } else {
      carregar();
      rodarUmaVez();
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final prefs = await SharedPreferences.getInstance();
  runApp(CalcKmApp(prefs: prefs));
  Future.delayed(const Duration(milliseconds: 500), _iniciarAds);
}

Future<void> _ativarSdkAds() async {
  if (adsProntos.value) return;
  await MobileAds.instance.initialize();
  adsProntos.value = true;
  InterstitialHelper.carregar();
}

void _iniciarAds() async {
  try {
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        await ConsentForm.loadAndShowConsentFormIfRequired((_) async {
          if (await ConsentInformation.instance.canRequestAds()) {
            await _ativarSdkAds();
          }
        });
        if (await ConsentInformation.instance.canRequestAds()) {
          await _ativarSdkAds();
        }
      },
      (_) async {
        await _ativarSdkAds();
      },
    );
  } catch (_) {
    await _ativarSdkAds();
  }
}
void mostrarAviso(BuildContext context, String msg, {Color? cor, SnackBarAction? action, int seg = 3}) {
  if (!context.mounted) return;
  final sm = ScaffoldMessenger.of(context);
  sm.clearSnackBars();
  sm.showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: cor,
      duration: Duration(seconds: seg),
      action: action,
    ),
  );
}

Future<void> abrirLinkExterno(BuildContext context, Uri uri, String erroMsg, {Uri? fallbackUri}) async {
  try {
    final intent = AndroidIntent(
      action: 'action_view',
      category: 'android.intent.category.BROWSABLE',
      data: uri.toString(),
    );
    await intent.launch();
  } catch (_) {
    if (fallbackUri != null) {
      try {
        final fb = AndroidIntent(
          action: 'action_view',
          category: 'android.intent.category.BROWSABLE',
          data: fallbackUri.toString(),
        );
        await fb.launch();
        return;
      } catch (_) {}
    }
    await Clipboard.setData(ClipboardData(text: (fallbackUri ?? uri).toString()));
    if (context.mounted) mostrarAviso(context, erroMsg);
  }
}

Future<void> compartilharSeguro(BuildContext context, String texto, String copiadoMsg) async {
  try {
    await Share.share(texto);
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: texto));
    if (context.mounted) mostrarAviso(context, copiadoMsg);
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
  if (!val.isFinite || val < 0) return 0.0;
  return val.clamp(0.0, 999999.99);
}

String formatInputNum(double v, {int maxDec = 2, bool useComma = true}) {
  if (!v.isFinite || v <= 0) return '';
  var s = v.toStringAsFixed(maxDec);
  if (maxDec > 2) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = '${s}00';
    final parts = s.split('.');
    if (parts.length == 2 && parts[1].length < 2) {
      s = '${parts[0]}.${parts[1].padRight(2, '0')}';
    }
  }
  return useComma ? s.replaceAll('.', ',') : s;
}

class DecimalInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var clean = newValue.text.replaceAll(RegExp(r'[^0-9.,]'), '');
    final matches = RegExp(r'[.,]').allMatches(clean).toList();
    if (matches.length > 1) {
      final lastIdx = matches.last.start;
      final decChar = clean[lastIdx];
      final intPart = clean.substring(0, lastIdx).replaceAll(RegExp(r'[.,]'), '');
      final fracPart = clean.substring(lastIdx + 1).replaceAll(RegExp(r'[.,]'), '');
      clean = '$intPart$decChar$fracPart';
    }
    if (clean.length > 10) clean = clean.substring(0, 10);
    if (clean == newValue.text) return newValue;
    return TextEditingValue(
      text: clean,
      selection: TextSelection.collapsed(offset: clean.length),
    );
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
    if (digits.length > 4) digits = digits.substring(digits.length - 4);
    if (digits.isEmpty || (int.tryParse(digits) ?? 0) == 0) {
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
  bool get useComma => !isEn;
  String get moeda => isEn ? '\$' : (isEs ? '\$' : 'R\$');
  String get distUnit => isEn ? 'mi' : 'km';
  String get distCap => isEn ? 'Mi' : 'Km';
  String get volUnit => isEn ? 'gal' : 'L';
  String get dataFmt => isEn ? 'MM/dd/yyyy' : 'dd/MM/yyyy';

  String fmtMoney(double v) {
    final val = v.isFinite ? v : 0.0;
    final sinal = val < 0 ? '-' : '';
    final fmt = NumberFormat('#,##0.00', isEn ? 'en_US' : 'pt_BR');
    final numStr = fmt.format(val.abs());
    if (isEn || isEs) return '$sinal$moeda$numStr';
    return '$sinal$moeda $numStr';
  }

  String fmtDist(double v) {
    final val = (v.isFinite && v >= 0) ? v : 0.0;
    final s = val.toStringAsFixed(1);
    return useComma ? s.replaceAll('.', ',') : s;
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
      'aviso_unidade': 'Unidade alterada! Confira o preço e consumo na aba Veículo.',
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
      'enviar_orcamento': 'Enviar orçamento ao passageiro',
      'orcamento_msg': 'Orçamento de Corrida ({k} km):\n• Somente Ida: {ida}\n• Ida e Volta: {iv}',
      'valor_copiado': 'Valor copiado!',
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
      'detalhe_gasto_dia': 'Combustível: {c} • Fixo: {f}',
      'media_hora': 'Média livre: {v}/hora',
      'salvar_resumo': 'Salvar resumo do dia',
      'enviar_resumo': 'Enviar resumo',
      'preencha_antes': 'Preencha os ganhos do dia antes de compartilhar.',
      'resumo_salvo': 'Resumo do dia salvo no histórico!',
      'hist_semana': 'Últimos 7 dias • Total livre: {v}',
      'item_removido': 'Registro removido do histórico.',
      'apagar_tudo_btn': 'APAGAR TUDO E RECOMEÇAR DO ZERO',
      'apagar_titulo': 'Apagar tudo?',
      'apagar_msg': 'Isso vai apagar histórico, ganhos e dados do veículo, mantendo seu idioma e nome.',
      'cancelar': 'Cancelar',
      'apagar_confirmar': 'Apagar tudo',
      'dados_zerados': 'Dados limpos! Pronto para começar do zero.',
      'privacidade': 'Política de Privacidade',
      'priv_anuncios': 'Privacidade de Anúncios',
      'aviso_legal': 'Aviso: Os valores são estimativas baseadas nos dados digitados pelo motorista.',
      'criado_por': 'Criado por Lázaro Alves',
      'sair_aviso': 'Pressione voltar novamente para sair',
      'link_copiado': 'Link copiado! Cole no seu navegador.',
      'resumo_copiado': 'Resumo copiado! Cole no WhatsApp ou onde desejar.',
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
      'aviso_unidade': 'Unit changed! Check fuel price and MPG in the Vehicle tab.',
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
      'enviar_orcamento': 'Send quote to passenger',
      'orcamento_msg': 'Ride Quote ({k} mi):\n• One Way: {ida}\n• Round Trip: {iv}',
      'valor_copiado': 'Amount copied!',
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
      'detalhe_gasto_dia': 'Fuel: {c} • Fixed: {f}',
      'media_hora': 'Net average: {v}/hour',
      'salvar_resumo': 'Save daily summary',
      'enviar_resumo': 'Share summary',
      'preencha_antes': 'Enter today\'s earnings before sharing.',
      'resumo_salvo': 'Daily summary saved to history!',
      'hist_semana': 'Last 7 days • Total net: {v}',
      'item_removido': 'Entry removed from history.',
      'apagar_tudo_btn': 'RESET ALL DATA AND START OVER',
      'apagar_titulo': 'Reset everything?',
      'apagar_msg': 'This will delete history, earnings and vehicle data, keeping your language and name.',
      'cancelar': 'Cancel',
      'apagar_confirmar': 'Reset all',
      'dados_zerados': 'Data cleared! Ready to start fresh.',
      'privacidade': 'Privacy Policy',
      'priv_anuncios': 'Ad Privacy Settings',
      'aviso_legal': 'Notice: Values are estimates based on driver inputs.',
      'criado_por': 'Created by Lázaro Alves',
      'sair_aviso': 'Press back again to exit',
      'link_copiado': 'Link copied! Paste it in your browser.',
      'resumo_copiado': 'Summary copied! Paste it into WhatsApp or anywhere.',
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
      'aviso_unidade': '¡Unidad cambiada! Revisa el precio y consumo en la pestaña Vehículo.',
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
      'enviar_orcamento': 'Enviar presupuesto al pasajero',
      'orcamento_msg': 'Presupuesto de Viaje ({k} km):\n• Solo Ida: {ida}\n• Ida y Vuelta: {iv}',
      'valor_copiado': '¡Valor copiado!',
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
      'detalhe_gasto_dia': 'Combustible: {c} • Fijo: {f}',
      'media_hora': 'Promedio neto: {v}/hora',
      'salvar_resumo': 'Guardar resumen del día',
      'enviar_resumo': 'Enviar resumen',
      'preencha_antes': 'Completa las ganancias del día antes de compartir.',
      'resumo_salvo': '¡Resumen del día guardado en el historial!',
      'hist_semana': 'Últimos 7 días • Total neto: {v}',
      'item_removido': 'Registro eliminado del historial.',
      'apagar_tudo_btn': 'BORRAR TODO Y EMPEZAR DE CERO',
      'apagar_titulo': '¿Borrar todo?',
      'apagar_msg': 'Esto borrará historial, ganancias y datos del vehículo, manteniendo tu idioma y nombre.',
      'cancelar': 'Cancelar',
      'apagar_confirmar': 'Borrar todo',
      'dados_zerados': '¡Datos borrados! Listo para empezar de cero.',
      'privacidade': 'Política de Privacidad',
      'priv_anuncios': 'Privacidad de Anuncios',
      'aviso_legal': 'Aviso: Los valores son estimaciones basadas en los datos ingresados por el conductor.',
      'criado_por': 'Creado por Lázaro Alves',
      'sair_aviso': 'Presiona atrás nuevamente para salir',
      'link_copiado': '¡Enlace copiado! Pégalo en tu navegador.',
      'resumo_copiado': '¡Resumen copiado! Pégalo en WhatsApp o donde quieras.',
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
  int _resetTick = 0;

  @override
  void initState() {
    super.initState();
    _escuro = widget.prefs.getBool('modo_escuro') ?? false;
    _ok = widget.prefs.getBool('setup_ok') ?? false;
    final salvo = widget.prefs.getString('app_lang');
    if (salvo != null && ['pt', 'en', 'es'].contains(salvo)) {
      _lang = salvo;
    } else {
      final sys = WidgetsBinding.instance.platformDispatcher.locale.languageCode.toLowerCase();
      _lang = (sys == 'en' || sys == 'es') ? sys : 'pt';
    }
    _aplicarEstiloBarra();
  }

  void _aplicarEstiloBarra() {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: _escuro ? Brightness.light : Brightness.dark,
        statusBarBrightness: _escuro ? Brightness.dark : Brightness.light,
      ),
    );
  }

  void _mudarTema() {
    setState(() => _escuro = !_escuro);
    widget.prefs.setBool('modo_escuro', _escuro);
    _aplicarEstiloBarra();
  }

  void _mudarIdioma(String novo) {
    setState(() => _lang = novo);
    widget.prefs.setString('app_lang', novo);
  }

  @override
  Widget build(BuildContext context) {
    final str = AppStrings(_lang);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Calc Km',
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final escalaSegura = mq.textScaler.scale(1.0).clamp(0.85, 1.15);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(escalaSegura)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      themeMode: _escuro ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF059669), brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFF3F4F6),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF059669), brightness: Brightness.dark),
      ),
      home: _ok
          ? TelaPrincipal(
              prefs: widget.prefs,
              str: str,
              escuro: _escuro,
              resetTick: _resetTick,
              onTema: _mudarTema,
              onLang: _mudarIdioma,
              onReset: () => setState(() {
                _resetTick++;
                _ok = false;
              }),
            )
          : CadastroPage(
              prefs: widget.prefs,
              str: str,
              langAtual: _lang,
              onLang: _mudarIdioma,
              onDone: () => setState(() => _ok = true),
            ),
    );
  }
}

class CadastroPage extends StatefulWidget {
  final SharedPreferences prefs;
  final AppStrings str;
  final String langAtual;
  final void Function(String) onLang;
  final VoidCallback onDone;
  const CadastroPage({
    super.key,
    required this.prefs,
    required this.str,
    required this.langAtual,
    required this.onLang,
    required this.onDone,
  });
  @override
  State<CadastroPage> createState() => _CadastroPageState();
}

class _CadastroPageState extends State<CadastroPage> {
  late final TextEditingController _nome;
  late String _veiculo;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _nome = TextEditingController(text: widget.prefs.getString('user_nome') ?? '');
    _veiculo = widget.prefs.getString('user_veiculo') ?? 'Carro';
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  void _salvar() {
    if (_salvando) return;
    final n = _nome.text.trim();
    if (n.isEmpty) {
      mostrarAviso(context, widget.str.t('erro_nome'));
      return;
    }
    _salvando = true;
    widget.prefs.setString('user_nome', n);
    widget.prefs.setString('user_veiculo', _veiculo);
    widget.prefs.setString('app_lang', widget.langAtual);
    widget.prefs.setBool('setup_ok', true);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    const idiomas = [
      {'code': 'pt', 'flag': '🇧🇷', 'label': 'Português'},
      {'code': 'en', 'flag': '🇺🇸', 'label': 'English'},
      {'code': 'es', 'flag': '🇪🇸', 'label': 'Español'},
    ];

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.speed_rounded, size: 52, color: Color(0xFF059669)),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(s.t('bem_vindo'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 4),
                      Text(s.t('sub_bv'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 13)),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _nome,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [LengthLimitingTextInputFormatter(25)],
                        onSubmitted: (_) => _salvar(),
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
                        child: Text(s.t('idioma'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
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
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: sel ? const Color(0xFF059669) : null),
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
  int _ultimaLargura = 0;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    adsProntos.addListener(_onAdsReady);
    retryBannerTick.addListener(_onRetryTick);
  }

  void _onAdsReady() {
    if (adsProntos.value && _ad == null && mounted && _ultimaLargura > 0) {
      _load(_ultimaLargura);
    }
  }

  void _onRetryTick() {
    if (adsProntos.value && !_ok && _ad == null && mounted && _ultimaLargura > 0) {
      if (_tentativas >= 5) _tentativas = 4;
      _load(_ultimaLargura);
    }
  }

  Future<void> _load(int largura) async {
    if (_tentativas >= 5) return;
    _tentativas++;
    try {
      final w = largura.clamp(320, 480);
      final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(w);
      if (size == null) return;
      late final BannerAd banner;
      banner = BannerAd(
        adUnitId: 'ca-app-pub-1196327630205054/4838010548',
        size: size,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            if (mounted) {
              setState(() {
                _ad = banner;
                _ok = true;
              });
            }
          },
          onAdFailedToLoad: (a, _) {
            a.dispose();
            _retry?.cancel();
            final espera = _tentativas <= 1 ? 5 : (_tentativas == 2 ? 15 : 60);
            _retry = Timer(Duration(seconds: espera), () {
              if (mounted && !_ok) _load(w);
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
    retryBannerTick.removeListener(_onRetryTick);
    _retry?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.truncate();
        if (w > 0 && _ultimaLargura != w) {
          _ultimaLargura = w;
          if (adsProntos.value && _ad == null && !_ok) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && adsProntos.value && _ad == null && !_ok) _load(w);
            });
          }
        }
        if (!_ok || _ad == null) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          height: _ad!.size.height.toDouble() + 4,
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.25)))),
          child: SizedBox(width: _ad!.size.width.toDouble(), height: _ad!.size.height.toDouble(), child: AdWidget(ad: _ad!)),
        );
      },
    );
  }
}
class TelaPrincipal extends StatefulWidget {
  final SharedPreferences prefs;
  final AppStrings str;
  final bool escuro;
  final int resetTick;
  final VoidCallback onTema;
  final void Function(String) onLang;
  final VoidCallback onReset;
  const TelaPrincipal({
    super.key,
    required this.prefs,
    required this.str,
    required this.escuro,
    required this.resetTick,
    required this.onTema,
    required this.onLang,
    required this.onReset,
  });
  @override
  State<TelaPrincipal> createState() => _TelaPrincipalState();
}

class _TelaPrincipalState extends State<TelaPrincipal> {
  int _aba = 0;
  DateTime? _ultimoBack;

  double get _custoKm {
    final p = (widget.prefs.getDouble('preco_comb') ?? 0.0).clamp(0.0, 999999.99);
    final c = (widget.prefs.getDouble('consumo_km_l') ?? 0.0).clamp(0.0, 999999.99);
    if (c <= 0) return 0.0;
    final val = p / c;
    return val.isFinite ? val.clamp(0.0, 99999.99) : 0.0;
  }

  void _addDia(double v, double km, double min) {
    final bAtual = (widget.prefs.getDouble('dia_bruto') ?? 0.0).clamp(0.0, 999999.99);
    final kAtual = (widget.prefs.getDouble('dia_km') ?? 0.0).clamp(0.0, 999999.99);
    final mAtual = (widget.prefs.getDouble('dia_min') ?? 0.0).clamp(0.0, 999999.99);
    if (bAtual <= 0 && kAtual <= 0 && mAtual <= 0) {
      widget.prefs.setString('dia_iso', DateFormat('yyyy-MM-dd').format(DateTime.now()));
    }
    widget.prefs.setDouble('dia_bruto', bAtual + v);
    widget.prefs.setDouble('dia_km', kAtual + km);
    widget.prefs.setDouble('dia_min', mAtual + min);
    final aviso = _custoKm <= 0 ? widget.str.t('corrida_salva_aviso') : widget.str.t('corrida_salva');
    mostrarAviso(context, aviso, cor: const Color(0xFF059669));
    setState(() {});
  }

  void _trocarIdiomaTopo(String novo) {
    final eraEn = widget.str.lang == 'en';
    final vaiEn = novo == 'en';
    widget.onLang(novo);
    if (eraEn != vaiEn && _custoKm > 0) {
      mostrarAviso(context, AppStrings(novo).t('aviso_unidade'), seg: 4);
    }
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
        final foco = FocusScope.of(context);
        if (foco.hasFocus) {
          foco.unfocus();
          return;
        }
        if (_aba != 0) {
          setState(() => _aba = 0);
          return;
        }
        final agora = DateTime.now();
        if (_ultimoBack == null || agora.difference(_ultimoBack!) > const Duration(seconds: 2)) {
          _ultimoBack = agora;
          mostrarAviso(context, s.t('sair_aviso'), seg: 2);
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
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
                          PopupMenuButton<String>(
                            tooltip: s.t('idioma'),
                            onSelected: _trocarIdiomaTopo,
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'pt', child: Text('🇧🇷 Português')),
                              PopupMenuItem(value: 'en', child: Text('🇺🇸 English')),
                              PopupMenuItem(value: 'es', child: Text('🇪🇸 Español')),
                            ],
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.withOpacity(0.45)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                s.lang.toUpperCase(),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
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
                            prefs: widget.prefs,
                            str: s,
                            custoKm: _custoKm,
                            resetTick: widget.resetTick,
                            onIrVeiculo: () => setState(() => _aba = 1),
                            onAdd: _addDia,
                          ),
                          AbaVeiculo(
                            prefs: widget.prefs,
                            str: s,
                            resetTick: widget.resetTick,
                            onSave: () => setState(() {}),
                          ),
                          AbaFecharDia(
                            prefs: widget.prefs,
                            str: s,
                            custoKm: _custoKm,
                            fixoDia: (widget.prefs.getDouble('custo_fixo_dia') ?? 0.0).clamp(0.0, 999999.99),
                            metaDia: (widget.prefs.getDouble('meta_diaria_livre') ?? 0.0).clamp(0.0, 999999.99),
                            brutoAtual: (widget.prefs.getDouble('dia_bruto') ?? 0.0).clamp(0.0, 999999.99),
                            kmAtual: (widget.prefs.getDouble('dia_km') ?? 0.0).clamp(0.0, 999999.99),
                            minAtual: (widget.prefs.getDouble('dia_min') ?? 0.0).clamp(0.0, 999999.99),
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
              retryBannerTick.value++;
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
  final SharedPreferences prefs;
  final AppStrings str;
  final double custoKm;
  final int resetTick;
  final VoidCallback onIrVeiculo;
  final void Function(double, double, double) onAdd;
  const AbaCorrida({
    super.key,
    required this.prefs,
    required this.str,
    required this.custoKm,
    required this.resetTick,
    required this.onIrVeiculo,
    required this.onAdd,
  });
  @override
  State<AbaCorrida> createState() => _AbaCorridaState();
}

class _AbaCorridaState extends State<AbaCorrida> {
  late final TextEditingController _val;
  late final TextEditingController _busca;
  late final TextEditingController _viagem;
  late final TextEditingController _tempo;
  late final TextEditingController _lucroPart;
  bool _part = false;
  bool _abrindoMaps = false;
  bool _enviandoOrc = false;
  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    _val = TextEditingController(text: widget.prefs.getString('rasc_val') ?? '');
    _busca = TextEditingController(text: widget.prefs.getString('rasc_busca') ?? '');
    _viagem = TextEditingController(text: widget.prefs.getString('rasc_viagem') ?? '');
    _tempo = TextEditingController(text: widget.prefs.getString('rasc_tempo') ?? '');
    _lucroPart = TextEditingController(text: widget.prefs.getString('rasc_part') ?? '');
    _part = widget.prefs.getBool('rasc_is_part') ?? false;
  }

  @override
  void didUpdateWidget(covariant AbaCorrida oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetTick != widget.resetTick) {
      _saveDebounce?.cancel();
      _val.clear();
      _busca.clear();
      _viagem.clear();
      _tempo.clear();
      _lucroPart.clear();
      _part = false;
    }
  }

  void _agendarRascunho() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), () {
      widget.prefs.setString('rasc_val', _val.text);
      widget.prefs.setString('rasc_busca', _busca.text);
      widget.prefs.setString('rasc_viagem', _viagem.text);
      widget.prefs.setString('rasc_tempo', _tempo.text);
      widget.prefs.setString('rasc_part', _lucroPart.text);
      widget.prefs.setBool('rasc_is_part', _part);
    });
  }

  void _limparRascunhoDisco() {
    _saveDebounce?.cancel();
    widget.prefs.remove('rasc_val');
    widget.prefs.remove('rasc_busca');
    widget.prefs.remove('rasc_viagem');
    widget.prefs.remove('rasc_tempo');
    widget.prefs.remove('rasc_part');
    widget.prefs.remove('rasc_is_part');
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _val.dispose();
    _busca.dispose();
    _viagem.dispose();
    _tempo.dispose();
    _lucroPart.dispose();
    super.dispose();
  }

  void _abrirMaps() {
    if (_abrindoMaps) return;
    _abrindoMaps = true;
    Future.delayed(const Duration(seconds: 1), () => _abrindoMaps = false);
    final hostMaps = ['maps', 'google', 'com'].join('.');
    abrirLinkExterno(
      context,
      Uri.parse('geo:0,0?q='),
      widget.str.t('link_copiado'),
      fallbackUri: Uri.https(hostMaps, '/'),
    );
  }

  void _limparComDesfazer() {
    FocusScope.of(context).unfocus();
    final bVal = _val.text;
    final bBusca = _busca.text;
    final bViagem = _viagem.text;
    final bTempo = _tempo.text;
    final bPart = _lucroPart.text;
    final bIsPart = _part;
    if (bVal.isEmpty && bBusca.isEmpty && bViagem.isEmpty && bTempo.isEmpty && bPart.isEmpty) return;

    _val.clear();
    _busca.clear();
    _viagem.clear();
    _tempo.clear();
    _lucroPart.clear();
    _limparRascunhoDisco();
    setState(() {});

    mostrarAviso(
      context,
      widget.str.t('campos_limpos'),
      seg: 4,
      action: SnackBarAction(
        label: widget.str.t('desfazer'),
        onPressed: () {
          if (!mounted) return;
          _val.text = bVal;
          _busca.text = bBusca;
          _viagem.text = bViagem;
          _tempo.text = bTempo;
          _lucroPart.text = bPart;
          _part = bIsPart;
          _agendarRascunho();
          setState(() {});
        },
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final v = parseNumSeguro(_val.text);
    final km = parseNumSeguro(_busca.text) + parseNumSeguro(_viagem.text);
    final m = parseTempoMinutos(_tempo.text);
    final custo = (km * widget.custoKm).clamp(0.0, 999999.99);
    final lucro = v - custo;
    final rKm = km > 0 ? (v / km).clamp(0.0, 99999.99) : 0.0;
    final rHora = m > 0 ? (v / (m / 60.0)).clamp(0.0, 99999.99) : 0.0;
    final desejoPart = parseNumSeguro(_lucroPart.text);
    final partida = custo + desejoPart;
    final idaVolta = (custo * 2) + (desejoPart * 1.85);
    final tem = v > 0 && km > 0;
    final temAlgumCampo = _val.text.isNotEmpty ||
        _busca.text.isNotEmpty ||
        _viagem.text.isNotEmpty ||
        _tempo.text.isNotEmpty ||
        _lucroPart.text.isNotEmpty;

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
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                  onSelected: (_) {
                    setState(() => _part = false);
                    _agendarRascunho();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('corrida_part'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)))),
                  selected: _part,
                  onSelected: (_) {
                    setState(() => _part = true);
                    _agendarRascunho();
                  },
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
                    _campo(_val, '${s.t('quanto_ganhar')} (${s.moeda})', action: TextInputAction.next),
                    const SizedBox(height: 8),
                  ] else ...[
                    _campo(_lucroPart, '${s.t('quanto_lucrar')} (${s.moeda})', action: TextInputAction.next),
                    const SizedBox(height: 8),
                  ],
                  Row(children: [
                    Expanded(child: _campo(_busca, s.t('dist_busca'), action: TextInputAction.next)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _campo(
                        _viagem,
                        s.t('dist_viagem'),
                        action: _part ? TextInputAction.done : TextInputAction.next,
                      ),
                    ),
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
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: s.fmtMoney(partida)));
                        mostrarAviso(context, s.t('valor_copiado'), seg: 2);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${s.t('somente_ida')}: ${s.fmtMoney(partida)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: s.fmtMoney(idaVolta)));
                        mostrarAviso(context, s.t('valor_copiado'), seg: 2);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${s.t('ida_volta')}: ${s.fmtMoney(idaVolta)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t('gasto_ida_volta').replaceAll('{a}', s.fmtMoney(custo)).replaceAll('{b}', s.fmtMoney(custo * 2)),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    if (partida > 0) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            if (_enviandoOrc) return;
                            _enviandoOrc = true;
                            Future.delayed(const Duration(seconds: 1), () => _enviandoOrc = false);
                            final txt = s.t('orcamento_msg')
                                .replaceAll('{k}', s.fmtDist(km))
                                .replaceAll('{ida}', s.fmtMoney(partida))
                                .replaceAll('{iv}', s.fmtMoney(idaVolta));
                            compartilharSeguro(context, txt, s.t('valor_copiado'));
                          },
                          icon: const Icon(Icons.share, size: 18),
                          label: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('enviar_orcamento'))),
                        ),
                      ),
                    ],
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
                    if (v > 0) ...[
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
                            FocusScope.of(context).unfocus();
                            _val.clear();
                            _busca.clear();
                            _viagem.clear();
                            _tempo.clear();
                            _limparRascunhoDisco();
                            widget.onAdd(v, km, m);
                            setState(() {});
                          },
                          icon: const Icon(Icons.add_circle_outline),
                          label: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('salvar_corrida'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (temAlgumCampo) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _limparComDesfazer,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(s.t('limpar_campos')),
            ),
          ],
        ],
      ),
    );
  }

  Widget _campo(TextEditingController c, String l, {TextInputAction action = TextInputAction.next}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: action,
        inputFormatters: [DecimalInputFormatter()],
        onChanged: (_) {
          setState(() {});
          _agendarRascunho();
        },
        onSubmitted: (_) {
          if (action == TextInputAction.done) FocusScope.of(context).unfocus();
        },
        decoration: InputDecoration(labelText: l, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      );

  Widget _campoTempo(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: [HoraMinFormatter()],
        onChanged: (_) {
          setState(() {});
          _agendarRascunho();
        },
        onSubmitted: (_) => FocusScope.of(context).unfocus(),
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
  final int resetTick;
  final VoidCallback onSave;
  const AbaVeiculo({
    super.key,
    required this.prefs,
    required this.str,
    required this.resetTick,
    required this.onSave,
  });
  @override
  State<AbaVeiculo> createState() => _AbaVeiculoState();
}

class _AbaVeiculoState extends State<AbaVeiculo> {
  late String _comb;
  late final TextEditingController _preco;
  late final TextEditingController _cons;
  late final TextEditingController _fixo;
  late final TextEditingController _meta;
  late final TextEditingController _pGas;
  late final TextEditingController _cGas;
  late final TextEditingController _pEta;
  late final TextEditingController _cEta;
  late final TextEditingController _pDie;
  late final TextEditingController _cDie;
  bool _abrindoLoja = false;

  @override
  void initState() {
    super.initState();
    _comb = widget.prefs.getString('tipo_comb') ?? 'Gasolina';
    final c = widget.str.useComma;
    _preco = TextEditingController(text: formatInputNum(widget.prefs.getDouble('preco_comb') ?? 0, useComma: c));
    _cons = TextEditingController(text: formatInputNum(widget.prefs.getDouble('consumo_km_l') ?? 0, useComma: c));
    _fixo = TextEditingController(text: formatInputNum(widget.prefs.getDouble('custo_fixo_dia') ?? 0, useComma: c));
    _meta = TextEditingController(text: formatInputNum(widget.prefs.getDouble('meta_diaria_livre') ?? 0, useComma: c));
    _pGas = TextEditingController(text: formatInputNum(widget.prefs.getDouble('cmp_p_gas') ?? 0, useComma: c));
    _cGas = TextEditingController(text: formatInputNum(widget.prefs.getDouble('cmp_c_gas') ?? 0, useComma: c));
    _pEta = TextEditingController(text: formatInputNum(widget.prefs.getDouble('cmp_p_eta') ?? 0, useComma: c));
    _cEta = TextEditingController(text: formatInputNum(widget.prefs.getDouble('cmp_c_eta') ?? 0, useComma: c));
    _pDie = TextEditingController(text: formatInputNum(widget.prefs.getDouble('cmp_p_die') ?? 0, useComma: c));
    _cDie = TextEditingController(text: formatInputNum(widget.prefs.getDouble('cmp_c_die') ?? 0, useComma: c));
  }

  @override
  void didUpdateWidget(covariant AbaVeiculo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetTick != widget.resetTick) {
      _comb = 'Gasolina';
      _preco.clear();
      _cons.clear();
      _fixo.clear();
      _meta.clear();
      _pGas.clear();
      _cGas.clear();
      _pEta.clear();
      _cEta.clear();
      _pDie.clear();
      _cDie.clear();
    }
  }

  @override
  void dispose() {
    _preco.dispose();
    _cons.dispose();
    _fixo.dispose();
    _meta.dispose();
    _pGas.dispose();
    _cGas.dispose();
    _pEta.dispose();
    _cEta.dispose();
    _pDie.dispose();
    _cDie.dispose();
    super.dispose();
  }

  void _salvar() {
    FocusScope.of(context).unfocus();
    widget.prefs.setString('tipo_comb', _comb);
    widget.prefs.setDouble('preco_comb', parseNumSeguro(_preco.text));
    widget.prefs.setDouble('consumo_km_l', parseNumSeguro(_cons.text));
    widget.prefs.setDouble('custo_fixo_dia', parseNumSeguro(_fixo.text));
    widget.prefs.setDouble('meta_diaria_livre', parseNumSeguro(_meta.text));
    widget.onSave();
    mostrarAviso(context, widget.str.t('veiculo_salvo'), cor: const Color(0xFF059669));
  }

  void _abrirOferta(String termo) {
    if (_abrindoLoja) return;
    _abrindoLoja = true;
    Future.delayed(const Duration(seconds: 1), () => _abrindoLoja = false);
    final q = Uri.encodeComponent(termo);
    if (widget.str.lang == 'pt') {
      abrirLinkExterno(
        context,
        Uri.parse('https://mercadolivre.com.br'),
        widget.str.t('link_copiado'),
      );
    } else {
      abrirLinkExterno(
        context,
        Uri.parse('https://amazon.com'),
        widget.str.t('link_copiado'),
      );
    }
  }

  String _nomeComb(AppStrings s, String id) {
    switch (id) {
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
  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final combs = ['Gasolina', 'Etanol', 'Diesel', 'GNV', 'Elétrico'];
    final nomeAtivo = _nomeComb(s, _comb);

    final labelPreco = _comb == 'GNV'
        ? '${s.t('preco_gnv')} (${s.moeda})'
        : (_comb == 'Elétrico'
            ? '${s.t('preco_ele')} (${s.moeda})'
            : '${s.t('preco_liq').replaceAll('{c}', nomeAtivo)} (${s.moeda})');

    final labelCons = _comb == 'GNV'
        ? s.t('cons_gnv')
        : (_comb == 'Elétrico' ? s.t('cons_ele') : s.t('cons_liq'));

    final pG = parseNumSeguro(_pGas.text);
    final cG = parseNumSeguro(_cGas.text);
    final pE = parseNumSeguro(_pEta.text);
    final cE = parseNumSeguro(_cEta.text);
    final pD = parseNumSeguro(_pDie.text);
    final cD = parseNumSeguro(_cDie.text);

    final candidatos = <Map<String, dynamic>>[];
    if (pG > 0 && cG > 0) candidatos.add({'nome': s.t('gasolina'), 'custo': pG / cG});
    if (pE > 0 && cE > 0) candidatos.add({'nome': s.t('etanol'), 'custo': pE / cE});
    if (pD > 0 && cD > 0) candidatos.add({'nome': s.t('diesel'), 'custo': pD / cD});
    candidatos.sort((a, b) => (a['custo'] as double).compareTo(b['custo'] as double));
    final melhor = candidatos.isNotEmpty ? candidatos.first : null;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.t('gastos_meta'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: combs.map((id) {
                      final sel = _comb == id;
                      return ChoiceChip(
                        label: Text(_nomeComb(s, id), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        selected: sel,
                        onSelected: (_) => setState(() => _comb = id),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _num(_preco, labelPreco, 'cmp_preco')),
                    const SizedBox(width: 8),
                    Expanded(child: _num(_cons, labelCons, 'cmp_cons')),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _num(_fixo, '${s.t('fixo_dia')} (${s.moeda})', 'cmp_fixo')),
                    const SizedBox(width: 8),
                    Expanded(child: _num(_meta, '${s.t('meta_dia')} (${s.moeda})', 'cmp_meta', action: TextInputAction.done)),
                  ]),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    onPressed: _salvar,
                    icon: const Icon(Icons.check_circle_outline),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('salvar_veiculo'), style: const TextStyle(fontWeight: FontWeight.bold))),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.t('qual_compensa'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  Text(s.t('compare_comb'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _num(_pGas, '${s.t('p_gas')} (${s.moeda})', 'cmp_p_gas')),
                    const SizedBox(width: 8),
                    Expanded(child: _num(_cGas, s.t('c_gas'), 'cmp_c_gas')),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _num(_pEta, '${s.t('p_eta')} (${s.moeda})', 'cmp_p_eta')),
                    const SizedBox(width: 8),
                    Expanded(child: _num(_cEta, s.t('c_eta'), 'cmp_c_eta')),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _num(_pDie, '${s.t('p_die')} (${s.moeda})', 'cmp_p_die')),
                    const SizedBox(width: 8),
                    Expanded(child: _num(_cDie, s.t('c_die'), 'cmp_c_die', action: TextInputAction.done)),
                  ]),
                  if (melhor != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFF059669).withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        s.t('melhor_comb')
                            .replaceAll('{c}', melhor['nome'] as String)
                            .replaceAll('{v}', s.fmtMoney(melhor['custo'] as double)),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.t('acessorios'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  Text(s.t('links_ext'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.phone_android, color: Color(0xFF059669)),
                    title: Text(s.t('suporte'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(s.t('ver_ofertas'), style: const TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _abrirOferta(s.t('suporte')),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.battery_charging_full, color: Color(0xFF059669)),
                    title: Text(s.t('carregador'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(s.t('ver_ofertas'), style: const TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _abrirOferta(s.t('carregador')),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.videocam_outlined, color: Color(0xFF059669)),
                    title: Text(s.t('camera'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(s.t('ver_ofertas'), style: const TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _abrirOferta(s.t('camera')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _num(TextEditingController c, String l, String prefKey, {TextInputAction action = TextInputAction.next}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: action,
        inputFormatters: [DecimalInputFormatter()],
        onChanged: (_) {
          if (prefKey.startsWith('cmp_p_') || prefKey.startsWith('cmp_c_')) {
            widget.prefs.setDouble(prefKey, parseNumSeguro(c.text));
          }
          setState(() {});
        },
        onSubmitted: (_) {
          if (action == TextInputAction.done) FocusScope.of(context).unfocus();
        },
        decoration: InputDecoration(labelText: l, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      );
}
class AbaFecharDia extends StatefulWidget {
  final SharedPreferences prefs;
  final AppStrings str;
  final double custoKm;
  final double fixoDia;
  final double metaDia;
  final double brutoAtual;
  final double kmAtual;
  final double minAtual;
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
  late final TextEditingController _bruto;
  late final TextEditingController _km;
  late final TextEditingController _tempo;

  @override
  void initState() {
    super.initState();
    final c = widget.str.useComma;
    _bruto = TextEditingController(text: formatInputNum(widget.brutoAtual, useComma: c));
    _km = TextEditingController(text: formatInputNum(widget.kmAtual, maxDec: 1, useComma: c));
    _tempo = TextEditingController(text: formatMinutosParaHHMM(widget.minAtual));
  }

  @override
  void didUpdateWidget(covariant AbaFecharDia oldWidget) {
    super.didUpdateWidget(oldWidget);
    final c = widget.str.useComma;
    if (oldWidget.brutoAtual != widget.brutoAtual &&
        (parseNumSeguro(_bruto.text) - widget.brutoAtual).abs() > 0.005) {
      _bruto.text = formatInputNum(widget.brutoAtual, useComma: c);
    }
    if (oldWidget.kmAtual != widget.kmAtual &&
        (parseNumSeguro(_km.text) - widget.kmAtual).abs() > 0.05) {
      _km.text = formatInputNum(widget.kmAtual, maxDec: 1, useComma: c);
    }
    if (oldWidget.minAtual != widget.minAtual &&
        (parseTempoMinutos(_tempo.text) - widget.minAtual).abs() > 0.5) {
      _tempo.text = formatMinutosParaHHMM(widget.minAtual);
    }
  }

  @override
  void dispose() {
    _bruto.dispose();
    _km.dispose();
    _tempo.dispose();
    super.dispose();
  }

  void _aoDigitarManual() {
    final b = parseNumSeguro(_bruto.text);
    final k = parseNumSeguro(_km.text);
    final m = parseTempoMinutos(_tempo.text);
    if ((widget.prefs.getString('dia_iso') ?? '').isEmpty && (b > 0 || k > 0 || m > 0)) {
      widget.prefs.setString('dia_iso', DateFormat('yyyy-MM-dd').format(DateTime.now()));
    }
    widget.prefs.setDouble('dia_bruto', b);
    widget.prefs.setDouble('dia_km', k);
    widget.prefs.setDouble('dia_min', m);
    widget.onSyncChanged();
    setState(() {});
  }

  List<Map<String, dynamic>> _hist() {
    final raw = widget.prefs.getString('hist_dias') ?? '[]';
    try {
      final dec = jsonDecode(raw);
      if (dec is List) {
        return dec.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  String _formatarDataItem(Map<String, dynamic> e) {
    final iso = (e['iso'] ?? '').toString();
    if (iso.isNotEmpty) {
      try {
        final dt = DateFormat('yyyy-MM-dd').parse(iso);
        return DateFormat(widget.str.dataFmt).format(dt);
      } catch (_) {}
    }
    return (e['dt'] ?? '').toString();
  }

  Future<void> _fechar(double b, double k, double m, double lucro) async {
    FocusScope.of(context).unfocus();
    final iso = (widget.prefs.getString('dia_iso') ?? '').isNotEmpty
        ? widget.prefs.getString('dia_iso')!
        : DateFormat('yyyy-MM-dd').format(DateTime.now());
    final lista = _hist();
    lista.insert(0, {'iso': iso, 'b': b, 'k': k, 'm': m, 'l': lucro});
    if (lista.length > 7) lista.removeRange(7, lista.length);
    await widget.prefs.setString('hist_dias', jsonEncode(lista));
    await widget.prefs.remove('dia_bruto');
    await widget.prefs.remove('dia_km');
    await widget.prefs.remove('dia_min');
    await widget.prefs.remove('dia_iso');
    _bruto.clear();
    _km.clear();
    _tempo.clear();
    widget.onSyncChanged();
    if (!mounted) return;
    setState(() {});
    mostrarAviso(context, widget.str.t('resumo_salvo'), cor: const Color(0xFF059669));
  }

  Future<void> _excluirItemHist(int idx) async {
    final lista = _hist();
    if (idx < 0 || idx >= lista.length) return;
    lista.removeAt(idx);
    await widget.prefs.setString('hist_dias', jsonEncode(lista));
    if (!mounted) return;
    setState(() {});
    mostrarAviso(context, widget.str.t('item_removido'));
  }

  Future<void> _confirmarReset() async {
    FocusScope.of(context).unfocus();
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
      final veiculoSalvo = widget.prefs.getString('user_veiculo') ?? 'Carro';
      final escuroSalvo = widget.prefs.getBool('modo_escuro') ?? false;
      await widget.prefs.clear();
      await widget.prefs.setString('app_lang', langSalvo);
      await widget.prefs.setString('user_nome', nomeSalvo);
      await widget.prefs.setString('user_veiculo', veiculoSalvo);
      await widget.prefs.setBool('modo_escuro', escuroSalvo);
      await widget.prefs.setBool('setup_ok', false);
      _bruto.clear();
      _km.clear();
      _tempo.clear();
      widget.onReset();
      if (!mounted) return;
      mostrarAviso(context, s.t('dados_zerados'), cor: const Color(0xFF059669));
    }
  }

  Future<PrivacyOptionsRequirementStatus> _statusPrivacidade() async {
    try {
      return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
    } catch (_) {
      return PrivacyOptionsRequirementStatus.notRequired;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.str;
    final b = parseNumSeguro(_bruto.text);
    final k = parseNumSeguro(_km.text);
    final m = parseTempoMinutos(_tempo.text);

    final lista = _hist();
    final isoHoje = (widget.prefs.getString('dia_iso') ?? '').isNotEmpty
        ? widget.prefs.getString('dia_iso')!
        : DateFormat('yyyy-MM-dd').format(DateTime.now());
    final jaDescontouFixoHoje = lista.any((e) => (e['iso'] ?? '') == isoHoje);

    final gastoComb = (k * widget.custoKm).clamp(0.0, 999999.99);
    final gastoFixo = (b > 0 && !jaDescontouFixoHoje) ? widget.fixoDia : 0.0;
    final gasto = gastoComb + gastoFixo;
    final lucro = b - gasto;
    final mediaHora = m > 0 ? (lucro / (m / 60.0)).clamp(-99999.99, 99999.99) : 0.0;
    final progReal = widget.metaDia > 0 ? (lucro / widget.metaDia) : 0.0;
    final progBarra = progReal.clamp(0.0, 1.0);
    final pctTexto = (progReal.clamp(0.0, 99.99) * 100).round();
    final totalSemana = lista.fold<double>(0.0, (acc, e) => acc + ((e['l'] ?? 0) as num).toDouble());

    final corLucro = lucro < 0
        ? const Color(0xFFDC2626)
        : (lucro > 0 ? const Color(0xFF059669) : Colors.grey);

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                    Text(
                      '$pctTexto%${progReal >= 1.0 && widget.metaDia > 0 ? ' 🏆' : ''} ${s.t('de')} ${s.fmtMoney(widget.metaDia)}',
                      style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: progBarra, minHeight: 8, color: const Color(0xFF059669)),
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
                  _f(_bruto, '${s.t('ganhou_hoje')} (${s.moeda})', action: TextInputAction.next),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _f(_km, s.t('total_dist_hoje'), action: TextInputAction.next)),
                    const SizedBox(width: 8),
                    Expanded(child: _fTempo(_tempo, s.t('tempo_h_min'))),
                  ]),
                  const SizedBox(height: 14),
                  Text(s.t('lucro_livre_hoje'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(s.fmtMoney(lucro), style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: corLucro)),
                  ),
                  if (gasto > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      s.t('detalhe_gasto_dia').replaceAll('{c}', s.fmtMoney(gastoComb)).replaceAll('{f}', s.fmtMoney(gastoFixo)),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                  if (m > 0 && b > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      s.t('media_hora').replaceAll('{v}', s.fmtMoney(mediaHora)),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: mediaHora < 0 ? const Color(0xFFDC2626) : const Color(0xFF059669)),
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
                            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
                          ),
                          onPressed: () {
                            if (b <= 0) {
                              mostrarAviso(context, s.t('preencha_antes'));
                              return;
                            }
                            InterstitialHelper.exibirEDepois(() => _fechar(b, k, m, lucro));
                          },
                          child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('salvar_resumo'), maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
                          ),
                          onPressed: () {
                            if (b <= 0 && k <= 0) {
                              mostrarAviso(context, s.t('preencha_antes'));
                              return;
                            }
                            final msg = s.t('share_msg')
                                .replaceAll('{b}', s.fmtMoney(b))
                                .replaceAll('{k}', s.fmtDist(k))
                                .replaceAll('{l}', s.fmtMoney(lucro));
                            InterstitialHelper.exibirEDepois(() => compartilharSeguro(context, msg, s.t('resumo_copiado')));
                          },
                          child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.t('enviar_resumo'), maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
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
              final dtTxt = _formatarDataItem(e);
              final lItem = ((e['l'] ?? 0) as num).toDouble();
              final bItem = ((e['b'] ?? 0) as num).toDouble();
              final kItem = ((e['k'] ?? 0) as num).toDouble();
              return Card(
                child: ListTile(
                  title: Text(
                    '$dtTxt • ${s.fmtMoney(lItem)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: Text(
                    '${s.fmtMoney(bItem)} • ${s.fmtDist(kItem)} ${s.distUnit}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.grey),
                    onPressed: () => _excluirItemHist(i),
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 32),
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
            child: Text(s.t('privacidade'), style: const TextStyle(fontSize: 12)),
          ),
          FutureBuilder<PrivacyOptionsRequirementStatus>(
            future: _statusPrivacidade(),
            builder: (context, snap) {
              if (snap.data != PrivacyOptionsRequirementStatus.required) {
                return const SizedBox.shrink();
              }
              return TextButton(
                onPressed: () {
                  ConsentForm.showPrivacyOptionsForm((_) {});
                },
                child: Text(s.t('priv_anuncios'), style: const TextStyle(fontSize: 12)),
              );
            },
          ),
          const SizedBox(height: 4),
          Text(s.t('aviso_legal'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 4),
          Text(s.t('criado_por'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _f(TextEditingController c, String l, {TextInputAction action = TextInputAction.next}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: action,
        inputFormatters: [DecimalInputFormatter()],
        onChanged: (_) => _aoDigitarManual(),
        onSubmitted: (_) {
          if (action == TextInputAction.done) FocusScope.of(context).unfocus();
        },
        decoration: InputDecoration(labelText: l, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      );

  Widget _fTempo(TextEditingController c, String l) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: [HoraMinFormatter()],
        onChanged: (_) => _aoDigitarManual(),
        onSubmitted: (_) => FocusScope.of(context).unfocus(),
        decoration: InputDecoration(
          labelText: l,
          hintText: '00h : 00m',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}
