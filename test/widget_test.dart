import 'package:boutique/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Produit _p(int id, double prix, {String cat = 'a'}) => Produit(
    id: id, nom: 'P$id', prix: prix, image: '', description: '', categorie: cat);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Produit.fromJson lit les champs de l\'API', () {
    final p = Produit.fromJson({
      'id': 1,
      'title': 'Sac',
      'price': 10,
      'image': 'x',
      'description': 'd',
      'category': 'c',
    });
    expect(p.nom, 'Sac');
    expect(p.prix, 10.0);
  });

  test('panier : total, ajout, retrait, vidage', () {
    final s = BoutiqueState(autoCharger: false);
    final a = _p(1, 10), b = _p(2, 5.5);
    s.ajouter(a);
    s.ajouter(b);
    expect(s.total, 15.5);
    s.retirer(a);
    expect(s.total, 5.5);
    s.viderPanier();
    expect(s.panier, isEmpty);
  });

  test('filtres : recherche, catégorie et favoris', () async {
    final s = BoutiqueState(autoCharger: false)
      ..produits = [_p(1, 1, cat: 'x'), _p(2, 2, cat: 'y')];
    expect(s.filtres.length, 2);
    s.filtreCat = 'x';
    expect(s.filtres.map((p) => p.id), [1]);
    s.filtreCat = 'Toutes';
    s.recherche = 'p2';
    expect(s.filtres.map((p) => p.id), [2]);
    s.recherche = '';
    await s.toggleFavori(2);
    s.basculerSoloFavoris();
    expect(s.filtres.map((p) => p.id), [2]);
  });
}
