# The climbs: where each begins and ends, and words that mark its road in OpenStreetMap.
CLIMBS = [
    # id, name, country, (start lat, lon), (end lat, lon), road marks, expected km
    ('alpe-dhuez', "Alpe d'Huez", 'France', (45.0605, 6.0377), (45.0922, 6.0704), ['D211'], 13.8),
    ('mont-ventoux', 'Mont Ventoux from Bédoin', 'France', (44.1246, 5.1797), (44.1737, 5.2788), ['D974'], 21.4),
    ('tourmalet', 'Col du Tourmalet from Luz', 'France', (42.8722, -0.0030), (42.9084, 0.1452), ['D918'], 19.0),
    ('galibier', 'Col du Galibier from Valloire', 'France', (45.1654, 6.4292), (45.0642, 6.4079), ['D902'], 18.1),
    ('stelvio', 'Stelvio from Prato', 'Italy', (46.6146, 10.5868), (46.5286, 10.4532), ['SS38'], 24.3),
    ('mortirolo', 'Mortirolo from Mazzo', 'Italy', (46.2597, 10.2561), (46.2492, 10.2993), ['Mortirolo'], 12.4),
    ('angliru', 'Angliru', 'Spain', (43.2310, -5.8810), (43.2257, -5.9379), ['Angliru', 'L’Angliru', "L'Angliru"], 12.5),
    ('sa-calobra', 'Sa Calobra', 'Mallorca', (39.8503, 2.7999), (39.8316, 2.8163), ['Ma-2141'], 9.5),
    ('transfagarasan', 'Transfăgărășan, north side', 'Romania', (45.7281, 24.5753), (45.6040, 24.6176), ['DN7C'], 30.0),
]

# How far beyond the two ends, in degrees of latitude and longitude, the road may stray.
MARGINS = {'mont-ventoux': (0.02, 0.07), 'angliru': (0.03, 0.03), 'transfagarasan': (0.012, 0.03)}
