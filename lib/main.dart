import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(ChangeNotifierProvider(
    create: (_) => BoutiqueState(),
    child: const MyApp(),
  ));
}

// --- MODELE ---
class Produit {
  final int id;
  final String nom;
  final double prix;
  final String image;
  final String description;
  final String categorie;

  Produit({
    required this.id,
    required this.nom,
    required this.prix,
    required this.image,
    required this.description,
    required this.categorie,
  });

  factory Produit.fromJson(Map<String, dynamic> j) => Produit(
        id: j['id'] as int,
        nom: j['title'] as String? ?? '',
        prix: (j['price'] as num? ?? 0).toDouble(),
        image: j['image'] as String? ?? '',
        description: j['description'] as String? ?? '',
        categorie: j['category'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': nom,
        'price': prix,
        'image': image,
        'description': description,
        'category': categorie,
      };
}

// --- ETAT AVEC PROVIDER ---
class BoutiqueState extends ChangeNotifier {
  static const _url = 'https://fakestoreapi.com/products';

  List<Produit> produits = [];
  final List<Produit> panier = [];
  Set<int> favoris = {};
  bool chargement = true;
  String? erreur;
  String _recherche = '';
  String _filtreCat = 'Toutes';
  bool _soloFavoris = false;

  BoutiqueState({bool autoCharger = true}) {
    if (autoCharger) charger();
  }

  String get recherche => _recherche;
  String get filtreCat => _filtreCat;
  bool get soloFavoris => _soloFavoris;

  set recherche(String v) {
    _recherche = v;
    notifyListeners();
  }

  set filtreCat(String v) {
    _filtreCat = v;
    notifyListeners();
  }

  void basculerSoloFavoris() {
    _soloFavoris = !_soloFavoris;
    notifyListeners();
  }

  List<Produit> get filtres {
    final q = _recherche.toLowerCase();
    return produits.where((p) {
      if (!p.nom.toLowerCase().contains(q)) return false;
      if (_filtreCat != 'Toutes' && p.categorie != _filtreCat) return false;
      if (_soloFavoris && !favoris.contains(p.id)) return false;
      return true;
    }).toList();
  }

  List<String> get categories =>
      ['Toutes', ...{for (final p in produits) p.categorie}];

  double get total => panier.fold(0.0, (s, p) => s + p.prix);

  List<Produit> _decoder(String json) => (jsonDecode(json) as List)
      .map((e) => Produit.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<void> charger() async {
    chargement = true;
    erreur = null;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    try {
      final res = await http
          .get(Uri.parse(_url))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) throw Exception('Erreur ${res.statusCode}');
      produits = _decoder(res.body);
      // Cache pour le mode hors-ligne
      await prefs.setString('cache_produits', res.body);
    } catch (_) {
      // Hors-ligne ou réponse invalide : on relit le cache
      final cache = prefs.getString('cache_produits');
      try {
        if (cache == null) throw const FormatException('pas de cache');
        produits = _decoder(cache);
      } catch (_) {
        erreur = 'Pas de connexion. Vérifie internet et réessaie.';
      }
    }

    favoris = (prefs.getStringList('favoris') ?? [])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
    chargement = false;
    notifyListeners();
  }

  Future<void> toggleFavori(int id) async {
    if (!favoris.remove(id)) favoris.add(id);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        'favoris', favoris.map((e) => e.toString()).toList());
  }

  void ajouter(Produit p) {
    panier.add(p);
    notifyListeners();
  }

  void retirer(Produit p) {
    panier.remove(p);
    notifyListeners();
  }

  void viderPanier() {
    panier.clear();
    notifyListeners();
  }

  Future<bool> ajouterProduit(String nom, double prix, String image) async {
    try {
      final res = await http
          .post(
            Uri.parse(_url),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'title': nom,
              'price': prix,
              'description': 'Nouveau produit',
              'image': image,
              'category': 'Divers',
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 || res.statusCode == 201) {
        // L'API ne renvoie que {id: ...} (et toujours le même) : on construit
        // le produit localement avec un id unique.
        final nouvelId =
            produits.fold<int>(0, (m, p) => p.id > m ? p.id : m) + 1;
        produits.insert(
          0,
          Produit(
            id: nouvelId,
            nom: nom,
            prix: prix,
            image: image,
            description: 'Nouveau produit',
            categorie: 'Divers',
          ),
        );
        notifyListeners();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}

// --- ROUTES AVEC GO_ROUTER ---
final router = GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, _) => const AccueilPage()),
    GoRoute(
      path: '/produit/:id',
      builder: (_, s) =>
          DetailPage(id: int.tryParse(s.pathParameters['id'] ?? '') ?? 0),
    ),
    GoRoute(path: '/panier', builder: (_, _) => const PanierPage()),
    GoRoute(path: '/ajout', builder: (_, _) => const AjoutPage()),
  ],
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        routerConfig: router,
        debugShowCheckedModeBanner: false,
        title: 'Ma Boutique',
      );
}

// --- ACCUEIL ---
class AccueilPage extends StatelessWidget {
  const AccueilPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<BoutiqueState>();
    final liste = s.filtres;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ma Boutique - API'),
        actions: [
          IconButton(
            tooltip: 'Favoris uniquement',
            icon: Icon(s.soloFavoris ? Icons.favorite : Icons.favorite_border),
            onPressed: s.basculerSoloFavoris,
          ),
          Stack(children: [
            IconButton(
              icon: const Icon(Icons.shopping_cart),
              onPressed: () => context.push('/panier'),
            ),
            if (s.panier.isNotEmpty)
              Positioned(
                right: 6,
                top: 6,
                child: CircleAvatar(
                  radius: 10,
                  backgroundColor: Colors.red,
                  child: Text(
                    '${s.panier.length}',
                    style: const TextStyle(fontSize: 11, color: Colors.white),
                  ),
                ),
              ),
          ]),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => context.push('/ajout'),
          ),
        ],
      ),
      body: s.chargement
          ? const Center(child: CircularProgressIndicator())
          : s.erreur != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(s.erreur!),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: s.charger,
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                )
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      onChanged: (v) => s.recherche = v,
                      decoration: const InputDecoration(
                        hintText: 'Rechercher...',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: s.categories
                          .map((c) => Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: ChoiceChip(
                                  label: Text(c),
                                  selected: s.filtreCat == c,
                                  onSelected: (_) => s.filtreCat = c,
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                  Expanded(
                    child: liste.isEmpty
                        ? const Center(child: Text('Aucun produit'))
                        : ListView.builder(
                            itemCount: liste.length,
                            itemBuilder: (ctx, i) {
                              final p = liste[i];
                              return Card(
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                child: ListTile(
                                  leading: Image.network(
                                    p.image,
                                    width: 50,
                                    height: 50,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.image),
                                  ),
                                  title: Text(p.nom,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle:
                                      Text('${p.prix} \$ - ${p.categorie}'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: Icon(
                                          s.favoris.contains(p.id)
                                              ? Icons.favorite
                                              : Icons.favorite_border,
                                          color: Colors.red,
                                        ),
                                        onPressed: () => s.toggleFavori(p.id),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                            Icons.add_shopping_cart),
                                        onPressed: () {
                                          s.ajouter(p);
                                          ScaffoldMessenger.of(ctx)
                                              .showSnackBar(SnackBar(
                                                  content: Text(
                                                      '${p.nom} ajouté')));
                                        },
                                      ),
                                    ],
                                  ),
                                  onTap: () =>
                                      context.push('/produit/${p.id}'),
                                ),
                              );
                            },
                          ),
                  ),
                ]),
    );
  }
}

// --- DETAIL ---
class DetailPage extends StatelessWidget {
  final int id;
  const DetailPage({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<BoutiqueState>();
    final p = s.produits.firstWhere(
      (e) => e.id == id,
      orElse: () => Produit(
          id: 0,
          nom: 'Introuvable',
          prix: 0,
          image: '',
          description: '',
          categorie: ''),
    );
    return Scaffold(
      appBar: AppBar(title: Text(p.nom, overflow: TextOverflow.ellipsis)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Image.network(
            p.image,
            height: 200,
            errorBuilder: (_, _, _) => const Icon(Icons.image, size: 100),
          ),
          const SizedBox(height: 16),
          Text(p.nom,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          Text('${p.prix} \$',
              style: const TextStyle(fontSize: 18, color: Colors.green)),
          const SizedBox(height: 12),
          Text(p.description),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: p.id == 0
                  ? null
                  : () {
                      s.ajouter(p);
                      context.push('/panier');
                    },
              child: const Text('Ajouter au panier'),
            ),
          ),
        ]),
      ),
    );
  }
}

// --- PANIER ---
class PanierPage extends StatelessWidget {
  const PanierPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<BoutiqueState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Mon Panier')),
      body: s.panier.isEmpty
          ? const Center(child: Text('Panier vide'))
          : Column(children: [
              Expanded(
                child: ListView.builder(
                  itemCount: s.panier.length,
                  itemBuilder: (_, i) {
                    final p = s.panier[i];
                    return ListTile(
                      leading: Image.network(
                        p.image,
                        width: 40,
                        errorBuilder: (_, _, _) => const Icon(Icons.image),
                      ),
                      title: Text(p.nom),
                      subtitle: Text('${p.prix} \$'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => s.retirer(p),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total :',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('${s.total.toStringAsFixed(2)} \$',
                        style: const TextStyle(
                            fontSize: 20, color: Colors.green)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      s.viderPanier();
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Commande validée !')));
                    },
                    child: const Text('Commander'),
                  ),
                ),
              ),
            ]),
    );
  }
}

// --- AJOUT ---
class AjoutPage extends StatefulWidget {
  const AjoutPage({super.key});

  @override
  State<AjoutPage> createState() => _AjoutPageState();
}

class _AjoutPageState extends State<AjoutPage> {
  final nom = TextEditingController();
  final prix = TextEditingController();
  final image = TextEditingController(text: 'https://i.pravatar.cc/300');
  bool envoi = false;

  @override
  void dispose() {
    nom.dispose();
    prix.dispose();
    image.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final s = context.read<BoutiqueState>();

    final n = nom.text.trim();
    final valeur = double.tryParse(prix.text.trim().replaceAll(',', '.'));
    if (n.isEmpty || valeur == null || valeur <= 0) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Nom obligatoire et prix valide (> 0) requis')));
      return;
    }

    setState(() => envoi = true);
    final ok = await s.ajouterProduit(n, valeur, image.text.trim());
    if (!mounted) return;
    setState(() => envoi = false);

    if (ok) {
      navigator.pop();
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('Erreur POST')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter un produit')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TextField(
              controller: nom,
              decoration: const InputDecoration(labelText: 'Nom *')),
          TextField(
              controller: prix,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Prix *')),
          TextField(
              controller: image,
              decoration: const InputDecoration(labelText: 'URL image')),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: envoi ? null : _envoyer,
              child: envoi
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Envoyer (POST)'),
            ),
          ),
        ]),
      ),
    );
  }
}
