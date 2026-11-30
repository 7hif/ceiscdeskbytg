// CEISCdesk - Catalogo local de maquinas.
// Lista salva no computador do tecnico, separada por categoria,
// com adicionar, editar, excluir, importar (substitui tudo) e exportar em CSV.

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const String _kCatalogKey = 'ceisc-catalog';
const String _kDisplayNameKey = 'ceisc-display-name';
const List<String> kCeiscCategories = ['SCS', 'SP', 'BRA', 'REC'];
const String _kNoCategory = 'Sem categoria';
const String _kAll = 'Todos';

class _Machine {
  String id;
  String name;
  String cat;
  String pwd;

  _Machine(
      {required this.id,
      required this.name,
      required this.cat,
      required this.pwd});

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'cat': cat, 'pwd': pwd};

  static _Machine? fromJson(dynamic j) {
    if (j is! Map) return null;
    final id = trimID('${j['id'] ?? ''}');
    if (id.isEmpty) return null;
    return _Machine(
      id: id,
      name: '${j['name'] ?? ''}'.trim(),
      cat: _normalizeCat('${j['cat'] ?? ''}'),
      pwd: '${j['pwd'] ?? ''}',
    );
  }
}

String _normalizeCat(String c) {
  final t = c.trim().toUpperCase();
  for (final k in kCeiscCategories) {
    if (k == t) return k;
  }
  return t.isEmpty ? '' : t;
}

class CeiscCatalogPage extends StatefulWidget {
  /// Retorna o ID digitado no campo "Controlar dispositivo remoto".
  final String Function()? typedId;

  const CeiscCatalogPage({Key? key, this.typedId}) : super(key: key);

  @override
  State<CeiscCatalogPage> createState() => _CeiscCatalogPageState();
}

class _CeiscCatalogPageState extends State<CeiscCatalogPage> {
  List<_Machine> _items = [];
  String _filter = _kAll;
  String _query = '';
  String _myName = '';
  final Set<String> _collapsed = {};
  final TextEditingController _searchCtrl = TextEditingController();

  static const Color _blue = Color(0xFF0141BF);
  static const Color _cyan = Color(0xFF22D3EE);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ---------- armazenamento ----------

  void _load() {
    try {
      _myName = bind.mainGetLocalOption(key: _kDisplayNameKey).trim();
    } catch (_) {
      _myName = '';
    }
    try {
      final raw = bind.mainGetLocalOption(key: _kCatalogKey);
      if (raw.isEmpty) {
        _items = [];
        return;
      }
      final data = jsonDecode(raw);
      if (data is List) {
        _items = data.map(_Machine.fromJson).whereType<_Machine>().toList();
      }
    } catch (e) {
      debugPrint('CEISC catalog load failed: $e');
      _items = [];
    }
  }

  Future<void> _save() async {
    final raw = jsonEncode(_items.map((m) => m.toJson()).toList());
    await bind.mainSetLocalOption(key: _kCatalogKey, value: raw);
  }

  // ---------- filtros ----------

  List<String> _sections() {
    final list = <String>[...kCeiscCategories];
    final hasOther = _items.any((m) => !kCeiscCategories.contains(m.cat));
    if (hasOther) list.add(_kNoCategory);
    if (_filter != _kAll) {
      return list.where((s) => s == _filter).toList();
    }
    return list;
  }

  List<_Machine> _machinesOf(String section) {
    final q = _query.trim().toLowerCase();
    final qId = q.replaceAll(' ', '');
    final list = _items.where((m) {
      final inSection = section == _kNoCategory
          ? !kCeiscCategories.contains(m.cat)
          : m.cat == section;
      if (!inSection) return false;
      if (q.isEmpty) return true;
      return m.name.toLowerCase().contains(q) ||
          (qId.isNotEmpty && m.id.contains(qId));
    }).toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  // ---------- acoes ----------

  Future<void> _connect(_Machine m) async {
    // Usa o nome do catalogo como apelido, para a aba da sessao mostrar o nome.
    if (m.name.isNotEmpty) {
      try {
        await bind.mainSetPeerAlias(id: m.id, alias: m.name);
      } catch (_) {}
    }
    if (!mounted) return;
    connect(context, m.id, password: m.pwd.isEmpty ? null : m.pwd);
  }

  Future<void> _addOrEdit({_Machine? edit}) async {
    final nameCtrl = TextEditingController(text: edit?.name ?? '');
    final idCtrl = TextEditingController(
        text: edit != null
            ? formatID(edit.id)
            : formatID(trimID(widget.typedId?.call() ?? '')));
    final pwdCtrl = TextEditingController(text: edit?.pwd ?? '');
    String? cat = edit != null && kCeiscCategories.contains(edit.cat)
        ? edit.cat
        : (_filter != _kAll && kCeiscCategories.contains(_filter)
            ? _filter
            : null);
    bool showPwd = false;
    String? error;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        return AlertDialog(
          title: Text(edit == null ? 'Adicionar máquina' : 'Editar máquina'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'Nome (ex.: Recepção)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(labelText: 'ID'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: cat,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: kCeiscCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setD(() => cat = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pwdCtrl,
                  obscureText: !showPwd,
                  decoration: InputDecoration(
                    labelText: 'Senha (opcional)',
                    suffixIcon: IconButton(
                      tooltip: showPwd ? 'Ocultar' : 'Mostrar',
                      icon: Icon(
                          showPwd ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setD(() => showPwd = !showPwd),
                    ),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                          fontSize: 13)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white),
              onPressed: () {
                final name = nameCtrl.text.trim();
                final id = trimID(idCtrl.text);
                if (name.isEmpty) {
                  setD(() => error = 'Informe o nome da máquina.');
                  return;
                }
                if (id.isEmpty) {
                  setD(() => error = 'Informe o ID da máquina.');
                  return;
                }
                if (cat == null) {
                  setD(() => error = 'Escolha a categoria.');
                  return;
                }
                final dup = _items.any((m) => m.id == id && m != edit);
                if (dup) {
                  setD(() => error = 'Já existe uma máquina com esse ID.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Salvar'),
            ),
          ],
        );
      }),
    );

    if (result == true) {
      final name = nameCtrl.text.trim();
      final id = trimID(idCtrl.text);
      setState(() {
        if (edit == null) {
          _items.add(
              _Machine(id: id, name: name, cat: cat!, pwd: pwdCtrl.text));
        } else {
          edit.id = id;
          edit.name = name;
          edit.cat = cat!;
          edit.pwd = pwdCtrl.text;
        }
      });
      await _save();
    }
    nameCtrl.dispose();
    idCtrl.dispose();
    pwdCtrl.dispose();
  }

  Future<void> _delete(_Machine m) async {
    final ok = await _confirm('Excluir máquina',
        'Excluir "${m.name}" (${formatID(m.id)}) do catálogo?', 'Excluir');
    if (ok) {
      setState(() => _items.remove(m));
      await _save();
    }
  }

  // ---------- nome do tecnico ----------

  Future<void> _editMyName() async {
    final ctrl = TextEditingController(text: _myName);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Seu nome'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                  'É o nome que o cliente vê na tela enquanto você está conectado. '
                  'Se ficar em branco, aparece o seu usuário do Windows.'),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                maxLength: 40,
                decoration: const InputDecoration(
                    labelText: 'Nome (ex.: Fulano - Suporte CEISC)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      final v = ctrl.text.trim();
      await bind.mainSetLocalOption(key: _kDisplayNameKey, value: v);
      setState(() => _myName = v);
    }
    ctrl.dispose();
  }

  // ---------- importar / exportar ----------

  Future<void> _export() async {
    if (_items.isEmpty) {
      await _info('Exportar', 'O catálogo está vazio.');
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Exportar catálogo'),
        content: const SizedBox(
          width: 380,
          child: Text(
              'O arquivo pode incluir as senhas das máquinas. Se incluir, '
              'trate-o como sigiloso e não o envie por canais abertos.'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop('nopwd'),
              child: const Text('Sem senhas')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop('pwd'),
              child: const Text('Com senhas')),
        ],
      ),
    );
    if (choice == null) return;
    String? path;
    try {
      path = await FilePicker.platform.saveFile(
        dialogTitle: 'Salvar catálogo',
        fileName: 'catalogo-ceiscdesk.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
    } catch (e) {
      await _info('Exportar', 'Não foi possível abrir a janela de salvar: $e');
      return;
    }
    if (path == null || path.isEmpty) return;
    if (!path.toLowerCase().endsWith('.csv')) path = '$path.csv';
    final withPwd = choice == 'pwd';
    final sb = StringBuffer();
    sb.write('\uFEFF');
    sb.write('categoria;nome;id;senha\r\n');
    final sorted = [..._items]..sort((a, b) {
        final c = a.cat.compareTo(b.cat);
        return c != 0 ? c : a.name.compareTo(b.name);
      });
    for (final m in sorted) {
      sb.write([m.cat, m.name, m.id, withPwd ? m.pwd : '']
          .map(_csvField)
          .join(';'));
      sb.write('\r\n');
    }
    try {
      await File(path).writeAsString(sb.toString(), encoding: utf8);
      await _info('Exportar',
          '${_items.length} máquina(s) exportada(s) para:\n$path');
    } catch (e) {
      await _info('Exportar', 'Erro ao salvar o arquivo: $e');
    }
  }

  Future<void> _import() async {
    FilePickerResult? res;
    try {
      res = await FilePicker.platform.pickFiles(
        dialogTitle: 'Importar catálogo',
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
      );
    } catch (e) {
      await _info('Importar', 'Não foi possível abrir a janela de arquivos: $e');
      return;
    }
    final path = res?.files.single.path;
    if (path == null) return;
    List<_Machine> parsed;
    try {
      final bytes = await File(path).readAsBytes();
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.contains('\uFFFD')) {
        // Arquivo salvo pelo Excel em ANSI (Windows-1252)
        text = latin1.decode(bytes);
      }
      parsed = _parseCsv(text);
    } catch (e) {
      await _info('Importar', 'Não foi possível ler o arquivo: $e');
      return;
    }
    if (parsed.isEmpty) {
      await _info('Importar',
          'Nenhuma máquina encontrada no arquivo. Confira se as colunas são: categoria; nome; id; senha.');
      return;
    }
    final ok = await _confirm(
        'Importar catálogo',
        'O catálogo atual (${_items.length} máquina(s)) será SUBSTITUÍDO '
            'pelas ${parsed.length} máquina(s) do arquivo. Continuar?',
        'Substituir');
    if (!ok) return;
    setState(() => _items = parsed);
    await _save();
    final other = parsed.where((m) => !kCeiscCategories.contains(m.cat)).length;
    await _info(
        'Importar',
        '${parsed.length} máquina(s) importada(s).' +
            (other > 0
                ? '\n$other sem categoria válida (ficam em "$_kNoCategory").'
                : ''));
  }

  static String _csvField(String v) {
    if (v.contains(';') ||
        v.contains(',') ||
        v.contains('"') ||
        v.contains('\n')) {
      return '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }

  static List<String> _splitCsvLine(String line, String sep) {
    final out = <String>[];
    final cur = StringBuffer();
    bool inQ = false;
    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (inQ) {
        if (ch == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            cur.write('"');
            i++;
          } else {
            inQ = false;
          }
        } else {
          cur.write(ch);
        }
      } else if (ch == '"') {
        inQ = true;
      } else if (ch == sep) {
        out.add(cur.toString());
        cur.clear();
      } else {
        cur.write(ch);
      }
    }
    out.add(cur.toString());
    return out;
  }

  static List<_Machine> _parseCsv(String text) {
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final lines = text
        .split(RegExp(r'\r\n|\n|\r'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];
    final first = lines.first;
    final sep = ';'.allMatches(first).length >= ','.allMatches(first).length
        ? ';'
        : ',';
    int iCat = 0, iName = 1, iId = 2, iPwd = 3;
    int start = 0;
    final header =
        _splitCsvLine(first, sep).map((h) => h.trim().toLowerCase()).toList();
    if (header.contains('id')) {
      start = 1;
      iId = header.indexOf('id');
      iCat = header.indexWhere((h) => h.startsWith('categ'));
      iName = header.indexWhere((h) => h.startsWith('nome') || h == 'name');
      iPwd = header.indexWhere((h) => h.startsWith('senha') || h == 'password');
    }
    final byId = <String, _Machine>{};
    for (int r = start; r < lines.length; r++) {
      final f = _splitCsvLine(lines[r], sep);
      String at(int i) => (i >= 0 && i < f.length) ? f[i].trim() : '';
      final id = trimID(at(iId));
      if (id.isEmpty) continue;
      byId[id] = _Machine(
        id: id,
        name: at(iName).isEmpty ? id : at(iName),
        cat: _normalizeCat(at(iCat)),
        pwd: (iPwd >= 0 && iPwd < f.length) ? f[iPwd] : '',
      );
    }
    return byId.values.toList();
  }

  // ---------- dialogos simples ----------

  Future<bool> _confirm(String title, String msg, String okText) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 380, child: Text(msg)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(okText)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _info(String title, String msg) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 380, child: SelectableText(msg)),
        actions: [
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _blue, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK')),
        ],
      ),
    );
  }

  // ---------- interface ----------

  Widget _toolbarButton(String label, IconData icon, VoidCallback onTap,
      {bool primary = false}) {
    if (primary) {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
            backgroundColor: _blue, foregroundColor: Colors.white),
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
    }
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Widget _chip(String label) {
    final selected = _filter == label;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: _blue,
      labelStyle: selected ? const TextStyle(color: Colors.white) : null,
      showCheckmark: false,
      onSelected: (_) => setState(() => _filter = label),
    );
  }

  Widget _sectionHeader(String s, int count) {
    final collapsed = _collapsed.contains(s);
    final muted = Theme.of(context).textTheme.bodySmall?.color;
    return InkWell(
      onTap: () => setState(() {
        if (collapsed) {
          _collapsed.remove(s);
        } else {
          _collapsed.add(s);
        }
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(collapsed ? Icons.chevron_right : Icons.expand_more,
                size: 18, color: muted),
            const SizedBox(width: 4),
            Text(s,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: s == _kNoCategory ? Colors.orange : _cyan)),
            const SizedBox(width: 8),
            Text(count == 1 ? '1 máquina' : '$count máquinas',
                style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(width: 8),
            Expanded(child: Divider(height: 1, color: muted?.withOpacity(0.3))),
          ],
        ),
      ),
    );
  }

  Widget _machineRow(_Machine m) {
    final muted = Theme.of(context).textTheme.bodySmall?.color;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.desktop_windows_outlined, size: 20, color: _cyan),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(formatID(m.id),
                    style: TextStyle(fontSize: 12, color: muted)),
              ],
            ),
          ),
          Text(m.pwd.isEmpty ? 'Sem senha' : 'Senha salva',
              style: TextStyle(fontSize: 12, color: muted)),
          const SizedBox(width: 4),
          IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => _addOrEdit(edit: m)),
          IconButton(
              tooltip: 'Excluir',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () => _delete(m)),
          const SizedBox(width: 4),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: _blue, foregroundColor: Colors.white),
            onPressed: () => _connect(m),
            child: const Text('Conectar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections();
    final children = <Widget>[];
    int shown = 0;
    for (final s in sections) {
      final list = _machinesOf(s);
      if (list.isEmpty && (_query.isNotEmpty || s == _kNoCategory)) continue;
      children.add(_sectionHeader(s, list.length));
      if (!_collapsed.contains(s)) {
        if (list.isEmpty) {
          children.add(Padding(
            padding: const EdgeInsets.only(left: 26, bottom: 8),
            child: Text('Nenhuma máquina nesta categoria.',
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodySmall?.color)),
          ));
        }
        children.addAll(list.map(_machineRow));
      }
      shown += list.length;
    }
    if (_query.isNotEmpty && shown == 0) {
      children.add(const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Center(child: Text('Nenhuma máquina encontrada.')),
      ));
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12, right: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                  'Catálogo · ${_items.length} ${_items.length == 1 ? 'máquina' : 'máquinas'}',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w600)),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _toolbarButton(_myName.isEmpty ? 'Seu nome' : _myName,
                    Icons.badge_outlined, _editMyName),
                _toolbarButton('Adicionar', Icons.add, () => _addOrEdit(),
                    primary: true),
                _toolbarButton('Importar', Icons.file_download_outlined, _import),
                _toolbarButton('Exportar', Icons.file_upload_outlined, _export),
              ]),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                height: 38,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: 'Buscar por nome ou ID',
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              _chip(_kAll),
              ...kCeiscCategories.map(_chip),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _items.isEmpty
                ? const Center(
                    child: Text(
                        'Catálogo vazio. Use "Adicionar" ou "Importar" para começar.',
                        textAlign: TextAlign.center))
                : ListView(children: children),
          ),
        ],
      ),
    );
  }
}
