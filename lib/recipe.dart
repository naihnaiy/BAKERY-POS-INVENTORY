import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ── Constants ─────────────────────────────────────────────────────────────────
const Color kRecipeGreen     = Color(0xFF1B7E4B);
const Color kRecipeGreenBg   = Color(0xFFE6F4ED);
const Color kRecipePrimary   = Color(0xFF355872);
const Color kRecipePrimaryBg = Color(0xFFEAF1F8);
const Color kRecipeOrange    = Color(0xFFCC5500);
const Color kRecipeOrangeBg  = Color(0xFFFFF0E6);
const Color kRecipeText      = Color(0xFF1A2D3D);
const Color kRecipeSubtext   = Color(0xFF8A96A3);
const Color kRecipeRed       = Color(0xFFB91C1C);
const Color kRecipeRedBg     = Color(0xFFFFEEEE);

final _sb = Supabase.instance.client;

TextStyle _ts(double size,
    {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w,color: color, fontFamily: 'Poppins');

Widget _label(String t) => Text(t, style: _ts(12, w: FontWeight.w600, color: Colors.black54));

InputDecoration _deco(String hint,
    {String? suffix, String? prefix}) =>
    InputDecoration(
      hintText: hint,
      prefixText: prefix,
      suffixText: suffix,
      hintStyle: _ts(12, color: Colors.grey.shade400),
      prefixStyle: _ts(13, color: Colors.black54),
      suffixStyle: _ts(13, color: Colors.black54),
      contentPadding: const EdgeInsets.symmetric(
          horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: Colors.grey.shade300)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: Colors.grey.shade300)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
              color: kRecipeGreen, width: 1.5)));

// ── Models ────────────────────────────────────────────────────────────────────
class _Ingredient {
  String materialId;
  String name;
  String unit;
  final TextEditingController qtyC;
  final TextEditingController notesC;

  _Ingredient({
    this.materialId = '',
    this.name = '',
    this.unit = '',
    required this.qtyC,
    required this.notesC,
  });

  Map<String, dynamic> toJson() => {
    'material_id': materialId,
    'name':        name,
    'unit':        unit,
    'qty':         double.tryParse(qtyC.text.trim()) ?? 0,
    'notes':       notesC.text.trim(),
  };

  static _Ingredient fromJson(Map<String, dynamic> j) => _Ingredient(
    materialId: j['material_id'] as String? ?? '',
    name:       j['name']        as String? ?? '-',
    unit:       j['unit']        as String? ?? '',
    qtyC:   TextEditingController(
        text: (j['qty'] as num? ?? 0).toString()),
    notesC: TextEditingController(
        text: j['notes'] as String? ?? ''),
  );
}

class _Step {
  int number;
  final TextEditingController instrC;

  _Step({required this.number, required this.instrC});

  Map<String, dynamic> toJson() => {
    'step':        number,
    'instruction': instrC.text.trim(),
  };

  static _Step fromJson(Map<String, dynamic> j) => _Step(
    number: (j['step'] as num? ?? 1).toInt(),
    instrC: TextEditingController(
        text: j['instruction'] as String? ?? ''),
  );
}

// ── Recipe List Screen ────────────────────────────────────────────────────────
class RecipeListScreen extends StatefulWidget {
  const RecipeListScreen({super.key});
  @override State<RecipeListScreen> createState() =>
      _RecipeListScreenState();
}

class _RecipeListScreenState extends State<RecipeListScreen> {
  List<Map<String, dynamic>> _recipes = [];
  bool   _loading = true;
  String _search  = '';
  final  _searchC = TextEditingController();

  @override
  void initState() { super.initState(); _fetch(); }

  @override
  void dispose() { _searchC.dispose(); super.dispose(); }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('recipes_v2')
            .select('id, name, description, yield_qty, '
                'yield_unit, ingredients, steps')
            .eq('owner_id', _sb.auth.currentUser!.id)
            .order('name'));
      setState(() {
        _recipes = rows.map((r) {
          final ingredients = (r['ingredients'] as List? ?? []);
          final steps       = (r['steps']       as List? ?? []);
          return <String, dynamic>{
            ...r,
            'ingredientCount': ingredients.length,
            'stepCount':       steps.length,
          };
        }).toList();
        _loading = false;
      });
    } catch (e) {
      debugPrint('fetch recipes: $e');
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteRecipe(String id) async {
    try {
      await _sb.from('recipes_v2').delete().eq('id', id);
      await _fetch();
      _snack('Recipe deleted', kRecipeRed);
    } catch (e) { _snack('Failed: $e', kRecipeRed); }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: _ts(13)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
  }

  List<Map<String, dynamic>> get _filtered {
    if (_search.isEmpty) return _recipes;
    return _recipes.where((r) =>
        (r['name'] as String).toLowerCase()
            .contains(_search.toLowerCase())).toList();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F5F5),
    body: SafeArea(child: Column(children: [

      // ── Header
      Container(color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            GestureDetector(onTap: () => Navigator.pop(context),
              child: const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Icon(Icons.arrow_back_ios_new_rounded,
                      size: 18, color: kRecipeText))),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text('Recipes', style: _ts(24, w: FontWeight.w800,
                  color: kRecipeText).copyWith(letterSpacing: -0.5)),
              Text('${_recipes.length} recipe${_recipes.length != 1 ? 's' : ''}',
                  style: _ts(12, color: kRecipeSubtext)),
            ])),
            GestureDetector(
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(
                      builder: (_) => const RecipeFormScreen()))
                  .then((_) => _fetch()),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                    color: kRecipeGreen,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(
                        color: kRecipeGreen.withOpacity(0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 3))]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.add_rounded,
                      color: Colors.white, size: 16),
                  const SizedBox(width: 4),
                  Text('Add Recipe', style: _ts(12,
                      w: FontWeight.w600, color: Colors.white)),
                ]))),
          ]),
          const SizedBox(height: 12),

          // Search bar
          TextField(
            controller: _searchC,
            onChanged: (v) => setState(() => _search = v),
            style: _ts(13),
            decoration: InputDecoration(
              hintText: 'Search recipes...',
              hintStyle: _ts(12, color: Colors.grey.shade400),
              prefixIcon: Icon(Icons.search_rounded,
                  color: Colors.grey.shade400, size: 20),
              suffixIcon: _search.isNotEmpty
                  ? GestureDetector(
                      onTap: () {
                        _searchC.clear();
                        setState(() => _search = '');
                      },
                      child: Icon(Icons.close_rounded,
                          color: Colors.grey.shade400, size: 18))
                  : null,
              filled: true,
              fillColor: Colors.grey.shade50,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 12),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                      color: kRecipeGreen, width: 1.5)))),
        ])),

      // ── List
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(
              color: kRecipeGreen))
          : _recipes.isEmpty
              ? _buildEmpty()
              : _filtered.isEmpty
                  ? Center(child: Text('No results for "$_search"',
                      style: _ts(13, color: kRecipeSubtext)))
                  : RefreshIndicator(
                      color: kRecipeGreen,
                      onRefresh: _fetch,
                      child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(
                              16, 14, 16, 24),
                          itemCount: _filtered.length,
                          itemBuilder: (_, i) =>
                              _recipeCard(_filtered[i])))),
    ])),
  );

  Widget _buildEmpty() => Center(child: Column(
      mainAxisSize: MainAxisSize.min, children: [
    Container(width: 64, height: 64,
        decoration: const BoxDecoration(
            color: kRecipeGreenBg, shape: BoxShape.circle),
        child: const Icon(Icons.restaurant_outlined,
            size: 28, color: kRecipeGreen)),
    const SizedBox(height: 14),
    Text('No recipes yet', style: _ts(15,
        w: FontWeight.w700, color: kRecipeText)),
    const SizedBox(height: 4),
    Text('Tap Add Recipe to create one',
        style: _ts(12, color: kRecipeSubtext)),
    const SizedBox(height: 16),
    ElevatedButton.icon(
      onPressed: () => Navigator.push(context,
          MaterialPageRoute(
              builder: (_) => const RecipeFormScreen()))
          .then((_) => _fetch()),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text('Add Recipe', style: _ts(13, w: FontWeight.w600)),
      style: ElevatedButton.styleFrom(
          backgroundColor: kRecipeGreen,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(
              horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          elevation: 0)),
  ]));

  Widget _recipeCard(Map<String, dynamic> r) {
    final ingredientCount = r['ingredientCount'] as int;
    final stepCount       = r['stepCount']       as int;
    final yieldQty  = ((r['yield_qty'] ?? 1) as num).toDouble();
    final yieldUnit = r['yield_unit'] as String? ?? 'pcs';
    final desc      = r['description'] as String?;

    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => RecipeDetailScreen(
              recipeId:   r['id']   as String,
              recipeName: r['name'] as String)))
          .then((_) => _fetch()),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.grey.shade200,
              blurRadius: 6, offset: const Offset(0, 3))],
          border: ingredientCount > 0
              ? Border.all(color: kRecipeGreen.withOpacity(0.25))
              : null,
        ),
        child: Row(children: [
          Container(width: 52, height: 52,
            decoration: BoxDecoration(color: kRecipeGreenBg,
                borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.restaurant_outlined,
                color: kRecipeGreen, size: 26)),
          const SizedBox(width: 14),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(r['name'] as String, style: _ts(14,
                w: FontWeight.bold, color: kRecipeText)),
            if (desc != null && desc.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(desc, style: _ts(11, color: kRecipeSubtext),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: [
              _chip(
                '${yieldQty % 1 == 0 ? yieldQty.toInt() : yieldQty} $yieldUnit',
                kRecipePrimaryBg, kRecipePrimary,
                Icons.restaurant_outlined),
              _chip(
                '$ingredientCount ingredient${ingredientCount != 1 ? 's' : ''}',
                kRecipeGreenBg, kRecipeGreen,
                Icons.science_outlined),
              _chip(
                '$stepCount step${stepCount != 1 ? 's' : ''}',
                kRecipeOrangeBg, kRecipeOrange,
                Icons.format_list_numbered_rounded),
            ]),
          ])),
          Column(mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => RecipeFormScreen(
                      existingId: r['id'] as String)))
                  .then((_) => _fetch()),
              child: Container(width: 32, height: 32,
                decoration: BoxDecoration(color: kRecipePrimaryBg,
                    borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.edit_outlined, size: 15,
                    color: kRecipePrimary))),
            const SizedBox(height: 6),
            GestureDetector(
              onTap: () => _confirmDelete(
                  r['id'] as String, r['name'] as String),
              child: Container(width: 32, height: 32,
                decoration: BoxDecoration(color: kRecipeRedBg,
                    borderRadius: BorderRadius.circular(8)),
                child: Icon(Icons.delete_outline, size: 15,
                    color: kRecipeRed))),
          ]),
        ]),
      ),
    );
  }

  Widget _chip(String label, Color bg, Color fg, IconData icon) =>
      Container(
        padding: const EdgeInsets.symmetric(
            horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: bg,
            borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 10, color: fg),
          const SizedBox(width: 4),
          Text(label, style: _ts(10, w: FontWeight.w600, color: fg)),
        ]));

  void _confirmDelete(String id, String name) =>
      showDialog<void>(context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          title: Text('Delete Recipe',
              style: _ts(16, w: FontWeight.bold)),
          content: Text('Delete "$name"? This cannot be undone.',
              style: _ts(13, color: Colors.black54)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel',
                    style: _ts(13, color: Colors.grey.shade600))),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _deleteRecipe(id);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: kRecipeRed,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
              child: Text('Delete', style: _ts(13))),
          ]));
}

// ── Recipe Form Screen (Add / Edit) ──────────────────────────────────────────
class RecipeFormScreen extends StatefulWidget {
  final String? existingId;
  const RecipeFormScreen({super.key, this.existingId});
  @override State<RecipeFormScreen> createState() =>
      _RecipeFormScreenState();
}

class _RecipeFormScreenState extends State<RecipeFormScreen> {
  bool get isEdit => widget.existingId != null;

  final _nameC      = TextEditingController();
  final _descC      = TextEditingController();
  final _yieldQtyC  = TextEditingController(text: '1');
  final _yieldUnitC = TextEditingController(text: 'pcs');

  List<_Ingredient>          _ingredients = [];
  List<_Step>                _steps       = [];
  List<Map<String, dynamic>> _materials   = [];

  bool _loading = true;
  bool _saving  = false;

  @override
  void initState() { super.initState(); _init(); }

  @override
  void dispose() {
    _nameC.dispose(); _descC.dispose();
    _yieldQtyC.dispose(); _yieldUnitC.dispose();
    for (final i in _ingredients) {
      i.qtyC.dispose(); i.notesC.dispose();
    }
    for (final s in _steps) { s.instrC.dispose(); }
    super.dispose();
  }

  Future<void> _init() async {
    await _fetchMaterials();
    if (isEdit) await _loadExisting();
    setState(() => _loading = false);
  }

  Future<void> _fetchMaterials() async {
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('raw_materials')
            .select('id, name, unit')
            .eq('is_active', true)
            .eq('owner_id', _sb.auth.currentUser!.id)
            .order('name'));
      setState(() => _materials = rows);
    } catch (e) { debugPrint('fetch materials: $e'); }
  }

  Future<void> _loadExisting() async {
    try {
      final r = await _sb.from('recipes_v2')
          .select('*')
          .eq('id', widget.existingId!)
          .single();
      _nameC.text      = r['name']        as String? ?? '';
      _descC.text      = r['description'] as String? ?? '';
      _yieldQtyC.text  =
          ((r['yield_qty'] ?? 1) as num).toString();
      _yieldUnitC.text = r['yield_unit']  as String? ?? 'pcs';

      final ingList = (r['ingredients'] as List? ?? [])
          .cast<Map<String, dynamic>>();
      final stepList = (r['steps'] as List? ?? [])
          .cast<Map<String, dynamic>>();

      setState(() {
        _ingredients = ingList.map(_Ingredient.fromJson).toList();
        _steps       = stepList.map(_Step.fromJson).toList();
      });
    } catch (e) { debugPrint('load existing: $e'); }
  }

  void _addIngredient() {
    if (_materials.isEmpty) {
      _snack('No raw materials. Add materials first.', kRecipeOrange);
      return;
    }
    setState(() => _ingredients.add(_Ingredient(
      materialId: _materials.first['id']   as String,
      name:       _materials.first['name'] as String,
      unit:       _materials.first['unit'] as String? ?? '',
      qtyC:       TextEditingController(),
      notesC:     TextEditingController(),
    )));
  }

  void _removeIngredient(int i) =>
      setState(() => _ingredients.removeAt(i));

  void _addStep() {
    setState(() => _steps.add(_Step(
      number: _steps.length + 1,
      instrC: TextEditingController(),
    )));
  }

  void _removeStep(int i) {
    setState(() {
      _steps.removeAt(i);
      for (int j = 0; j < _steps.length; j++) {
        _steps[j] = _Step(
            number: j + 1, instrC: _steps[j].instrC);
      }
    });
  }

  Future<void> _save() async {
    if (_nameC.text.trim().isEmpty) {
      _snack('Enter a recipe name', kRecipeOrange); return;
    }
    setState(() => _saving = true);
    try {
      final yieldQty =
          double.tryParse(_yieldQtyC.text.trim()) ?? 1;
      final ingredients = _ingredients
          .where((i) =>
              i.materialId.isNotEmpty &&
              (double.tryParse(i.qtyC.text.trim()) ?? 0) > 0)
          .map((i) => i.toJson())
          .toList();
      final steps = _steps
          .where((s) => s.instrC.text.trim().isNotEmpty)
          .map((s) => s.toJson())
          .toList();

      if (isEdit) {
        await _sb.from('recipes_v2').update({
          'name':        _nameC.text.trim(),
          'description': _descC.text.trim(),
          'yield_qty':   yieldQty,
          'yield_unit':  _yieldUnitC.text.trim(),
          'ingredients': ingredients,
          'steps':       steps,
          'updated_at':  DateTime.now().toIso8601String(),
        }).eq('id', widget.existingId!);
      } else {
        await _sb.from('recipes_v2').insert({
          'owner_id':    _sb.auth.currentUser!.id,
          'name':        _nameC.text.trim(),
          'description': _descC.text.trim(),
          'yield_qty':   yieldQty,
          'yield_unit':  _yieldUnitC.text.trim(),
          'ingredients': ingredients,
          'steps':       steps,
        });
      }
      if (mounted) Navigator.pop(context);
      _snack(isEdit ? 'Recipe updated' : 'Recipe created',
          kRecipeGreen);
    } catch (e) {
      setState(() => _saving = false);
      _snack('Failed: $e', kRecipeRed);
    }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: _ts(13)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F5F5),
    body: SafeArea(child: Column(children: [

      // ── Header
      Container(color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Row(children: [
          GestureDetector(onTap: () => Navigator.pop(context),
            child: const Padding(
                padding: EdgeInsets.only(right: 10),
                child: Icon(Icons.arrow_back_ios_new_rounded,
                    size: 18, color: kRecipeText))),
          Expanded(child: Text(
              isEdit ? 'Edit Recipe' : 'New Recipe',
              style: _ts(22, w: FontWeight.w800, color: kRecipeText)
                  .copyWith(letterSpacing: -0.5))),
          GestureDetector(
            onTap: _saving ? null : _save,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                  color: _saving
                      ? Colors.grey.shade300 : kRecipeGreen,
                  borderRadius: BorderRadius.circular(20)),
              child: _saving
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : Text('Save', style: _ts(13,
                      w: FontWeight.w600, color: Colors.white)))),
        ])),

      // ── Form body
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(
              color: kRecipeGreen))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [

                // ── Basic info
                _card(children: [
                  _label('Recipe Name'),
                  const SizedBox(height: 6),
                  TextField(controller: _nameC, style: _ts(13),
                      decoration: _deco('e.g. Pandesal')),
                  const SizedBox(height: 14),
                  _label('Description (optional)'),
                  const SizedBox(height: 6),
                  TextField(controller: _descC, maxLines: 2,
                      style: _ts(13),
                      decoration: _deco(
                          'e.g. Classic Filipino bread roll')),
                  const SizedBox(height: 14),
                  _label('Yield (how much this recipe makes)'),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: TextField(
                        controller: _yieldQtyC, style: _ts(13),
                        keyboardType:
                            const TextInputType.numberWithOptions(
                                decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^\d+\.?\d{0,2}'))
                        ],
                        decoration: _deco('e.g. 50'))),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(
                        controller: _yieldUnitC, style: _ts(13),
                        decoration: _deco('e.g. pcs, loaves'))),
                  ]),
                ]),
                const SizedBox(height: 16),

                // ── Ingredients header
                _sectionHeader(
                  icon:  Icons.science_outlined,
                  color: kRecipeGreen,
                  bg:    kRecipeGreenBg,
                  title: 'Ingredients',
                  count: _ingredients.length,
                  label: 'Add',
                  onAdd: _addIngredient,
                ),
                const SizedBox(height: 10),

                if (_ingredients.isEmpty)
                  _emptyHint('No ingredients yet — tap Add'),

                ..._ingredients.asMap().entries.map(
                    (e) => _ingredientRow(e.key, e.value)),

                const SizedBox(height: 16),

                // ── Steps header
                _sectionHeader(
                  icon:  Icons.format_list_numbered_rounded,
                  color: kRecipeOrange,
                  bg:    kRecipeOrangeBg,
                  title: 'Steps',
                  count: _steps.length,
                  label: 'Add Step',
                  onAdd: _addStep,
                ),
                const SizedBox(height: 10),

                if (_steps.isEmpty)
                  _emptyHint('No steps yet — tap Add Step'),

                ..._steps.asMap().entries.map(
                    (e) => _stepRow(e.key, e.value)),
              ])),
    ])),
  );

  // ── Ingredient row ────────────────────────────────────────────────────────
  Widget _ingredientRow(int index, _Ingredient ing) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kRecipeGreen.withOpacity(0.2)),
            boxShadow: [BoxShadow(color: Colors.grey.shade100,
                blurRadius: 4, offset: const Offset(0, 2))]),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            Container(width: 24, height: 24,
              decoration: BoxDecoration(color: kRecipeGreenBg,
                  shape: BoxShape.circle),
              child: Center(child: Text('${index + 1}',
                  style: _ts(11, w: FontWeight.w700,
                      color: kRecipeGreen)))),
            const SizedBox(width: 8),
            Expanded(child: Text('Ingredient ${index + 1}',
                style: _ts(12, w: FontWeight.w600,
                    color: kRecipeText))),
            GestureDetector(
              onTap: () => _removeIngredient(index),
              child: Container(width: 28, height: 28,
                decoration: BoxDecoration(color: kRecipeRedBg,
                    borderRadius: BorderRadius.circular(6)),
                child: Icon(Icons.close_rounded,
                    size: 14, color: kRecipeRed))),
          ]),
          const SizedBox(height: 10),

          // Material dropdown
          _label('Raw Material'), const SizedBox(height: 4),
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(10)),
            child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
              value: ing.materialId.isEmpty ? null : ing.materialId,
              hint: Text('Select material',
                  style: _ts(12, color: Colors.grey.shade400)),
              isExpanded: true,
              icon: const Icon(Icons.keyboard_arrow_down, size: 18),
              style: _ts(13, color: Colors.black87),
              items: _materials.map((m) => DropdownMenuItem(
                value: m['id'] as String,
                child: Text('${m['name']} (${m['unit']})',
                    style: _ts(13)),
              )).toList(),
              onChanged: (v) {
                if (v == null) return;
                final mat = _materials.firstWhere(
                    (m) => m['id'] == v);
                setState(() {
                  _ingredients[index].materialId =
                      mat['id']   as String;
                  _ingredients[index].name =
                      mat['name'] as String;
                  _ingredients[index].unit =
                      mat['unit'] as String? ?? '';
                });
              },
            ))),
          const SizedBox(height: 10),

          // Qty + notes
          Row(children: [
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              _label('Qty (${ing.unit.isNotEmpty ? ing.unit : 'unit'})'),
              const SizedBox(height: 4),
              TextField(
                  controller: ing.qtyC,
                  style: _ts(13),
                  keyboardType:
                      const TextInputType.numberWithOptions(
                          decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+\.?\d{0,3}'))
                  ],
                  decoration: _deco('e.g. 2')),
            ])),
            const SizedBox(width: 10),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              _label('Notes (optional)'),
              const SizedBox(height: 4),
              TextField(
                  controller: ing.notesC,
                  style: _ts(13),
                  decoration: _deco('e.g. sifted')),
            ])),
          ]),
        ]));

  // ── Step row ──────────────────────────────────────────────────────────────
  Widget _stepRow(int index, _Step step) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: kRecipeOrange.withOpacity(0.2)),
            boxShadow: [BoxShadow(color: Colors.grey.shade100,
                blurRadius: 4, offset: const Offset(0, 2))]),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Container(width: 28, height: 28,
            decoration: BoxDecoration(
                color: kRecipeOrangeBg,
                borderRadius: BorderRadius.circular(8)),
            child: Center(child: Text('${index + 1}',
                style: _ts(12, w: FontWeight.w700,
                    color: kRecipeOrange)))),
          const SizedBox(width: 10),
          Expanded(child: TextField(
              controller: step.instrC,
              maxLines: 3,
              style: _ts(13),
              decoration: _deco(
                  'e.g. Mix flour and sugar until combined'))),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _removeStep(index),
            child: Container(width: 28, height: 28,
              decoration: BoxDecoration(color: kRecipeRedBg,
                  borderRadius: BorderRadius.circular(6)),
              child: Icon(Icons.close_rounded,
                  size: 14, color: kRecipeRed))),
        ]));

  // ── Helpers ───────────────────────────────────────────────────────────────
  Widget _card({required List<Widget> children}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.grey.shade200,
            blurRadius: 6, offset: const Offset(0, 3))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: children));

  Widget _sectionHeader({
    required IconData icon,
    required Color color,
    required Color bg,
    required String title,
    required int count,
    required String label,
    required VoidCallback onAdd,
  }) =>
      Row(children: [
        Container(width: 32, height: 32,
            decoration: BoxDecoration(color: bg,
                borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 16, color: color)),
        const SizedBox(width: 10),
        Text(title, style: _ts(14, w: FontWeight.w700,
            color: kRecipeText)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(
              horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: bg,
              borderRadius: BorderRadius.circular(20)),
          child: Text('$count',
              style: _ts(11, w: FontWeight.w700, color: color))),
        const Spacer(),
        GestureDetector(
          onTap: onAdd,
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: color,
                borderRadius: BorderRadius.circular(20)),
            child: Text(label, style: _ts(11,
                w: FontWeight.w600, color: Colors.white)))),
      ]);

  Widget _emptyHint(String msg) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200)),
    child: Center(child: Text(msg,
        style: _ts(12, color: kRecipeSubtext))));
}

// ── Recipe Detail Screen ──────────────────────────────────────────────────────
class RecipeDetailScreen extends StatefulWidget {
  final String recipeId;
  final String recipeName;
  const RecipeDetailScreen({
    super.key,
    required this.recipeId,
    required this.recipeName,
  });
  @override State<RecipeDetailScreen> createState() =>
      _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  Map<String, dynamic>? _recipe;
  bool _loading = true;

  @override
  void initState() { super.initState(); _fetch(); }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final r = await _sb.from('recipes_v2')
          .select('*')
          .eq('id', widget.recipeId)
          .single();
      setState(() { _recipe = r; _loading = false; });
    } catch (e) { setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    final recipe      = _recipe;
    final ingredients = recipe == null ? <dynamic>[]
        : (recipe['ingredients'] as List? ?? []);
    final steps       = recipe == null ? <dynamic>[]
        : (recipe['steps'] as List? ?? []);
    final yieldQty    = recipe == null ? 1.0
        : ((recipe['yield_qty'] ?? 1) as num).toDouble();
    final yieldUnit   = recipe?['yield_unit'] as String? ?? 'pcs';
    final desc        = recipe?['description'] as String?;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(child: Column(children: [

        // ── Header
        Container(color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          child: Row(children: [
            GestureDetector(onTap: () => Navigator.pop(context),
              child: const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Icon(Icons.arrow_back_ios_new_rounded,
                      size: 18, color: kRecipeText))),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(widget.recipeName, style: _ts(20,
                  w: FontWeight.w800, color: kRecipeText)
                  .copyWith(letterSpacing: -0.3)),
              Text('${yieldQty % 1 == 0
                  ? yieldQty.toInt() : yieldQty} $yieldUnit',
                  style: _ts(12, color: kRecipeSubtext)),
            ])),
            GestureDetector(
              onTap: () => Navigator.pushReplacement(context,
                  MaterialPageRoute(builder: (_) => RecipeFormScreen(
                      existingId: widget.recipeId)))
                  .then((_) => _fetch()),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                    color: kRecipePrimary,
                    borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min,
                    children: [
                  const Icon(Icons.edit_outlined,
                      color: Colors.white, size: 14),
                  const SizedBox(width: 4),
                  Text('Edit', style: _ts(12,
                      w: FontWeight.w600, color: Colors.white)),
                ]))),
          ])),

        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator(
                color: kRecipeGreen))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [

                  // Description
                  if (desc != null && desc.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(
                              color: Colors.grey.shade200,
                              blurRadius: 6,
                              offset: const Offset(0, 3))]),
                      child: Text(desc,
                          style: _ts(13, color: kRecipeSubtext))),
                    const SizedBox(height: 16),
                  ],

                  // ── Ingredients
                  if (ingredients.isNotEmpty) ...[
                    _detailSectionTitle('Ingredients',
                        Icons.science_outlined, kRecipeGreen,
                        kRecipeGreenBg),
                    const SizedBox(height: 10),
                    ...ingredients.asMap().entries.map((e) {
                      final i = e.value as Map<String, dynamic>;
                      final qty  = (i['qty']  as num? ?? 0).toDouble();
                      final unit = i['unit']  as String? ?? '';
                      final name = i['name']  as String? ?? '-';
                      final notes = i['notes'] as String?;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: kRecipeGreen.withOpacity(0.15)),
                            boxShadow: [BoxShadow(
                                color: Colors.grey.shade100,
                                blurRadius: 4,
                                offset: const Offset(0, 2))]),
                        child: Row(children: [
                          Container(width: 36, height: 36,
                            decoration: BoxDecoration(
                                color: kRecipeGreenBg,
                                borderRadius:
                                    BorderRadius.circular(10)),
                            child: Center(child: Text(
                                '${e.key + 1}',
                                style: _ts(13, w: FontWeight.w700,
                                    color: kRecipeGreen)))),
                          const SizedBox(width: 12),
                          Expanded(child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                            Text(name, style: _ts(13,
                                w: FontWeight.w600,
                                color: kRecipeText)),
                            if (notes != null && notes.isNotEmpty)
                              Text(notes, style: _ts(11,
                                  color: kRecipeSubtext)),
                          ])),
                          Text(
                              '${qty % 1 == 0 ? qty.toInt() : qty} $unit',
                              style: _ts(13, w: FontWeight.w700,
                                  color: kRecipeGreen)),
                        ]));
                    }),
                    const SizedBox(height: 16),
                  ],

                  // ── Steps
                  if (steps.isNotEmpty) ...[
                    _detailSectionTitle('Steps',
                        Icons.format_list_numbered_rounded,
                        kRecipeOrange, kRecipeOrangeBg),
                    const SizedBox(height: 10),
                    ...steps.asMap().entries.map((e) {
                      final s = e.value as Map<String, dynamic>;
                      final instr =
                          s['instruction'] as String? ?? '-';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: kRecipeOrange.withOpacity(0.15)),
                            boxShadow: [BoxShadow(
                                color: Colors.grey.shade100,
                                blurRadius: 4,
                                offset: const Offset(0, 2))]),
                        child: Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                          Container(width: 28, height: 28,
                            decoration: BoxDecoration(
                                color: kRecipeOrangeBg,
                                borderRadius:
                                    BorderRadius.circular(8)),
                            child: Center(child: Text(
                                '${e.key + 1}',
                                style: _ts(12, w: FontWeight.w700,
                                    color: kRecipeOrange)))),
                          const SizedBox(width: 12),
                          Expanded(child: Text(instr,
                              style: _ts(13, color: kRecipeText))),
                        ]));
                    }),
                  ],

                  if (ingredients.isEmpty && steps.isEmpty)
                    Center(child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      const SizedBox(height: 40),
                      const Icon(Icons.restaurant_outlined,
                          size: 48, color: kRecipeGreenBg),
                      const SizedBox(height: 12),
                      Text('No details yet',
                          style: _ts(14, w: FontWeight.w600,
                              color: kRecipeSubtext)),
                      const SizedBox(height: 4),
                      Text('Tap Edit to add ingredients and steps',
                          style: _ts(12, color: kRecipeSubtext)),
                    ])),
                ])),
      ])),
    );
  }

  Widget _detailSectionTitle(String title, IconData icon,
      Color color, Color bg) =>
      Row(children: [
        Container(width: 32, height: 32,
            decoration: BoxDecoration(color: bg,
                borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 16, color: color)),
        const SizedBox(width: 10),
        Text(title, style: _ts(14, w: FontWeight.w700,
            color: kRecipeText)),
      ]);
}