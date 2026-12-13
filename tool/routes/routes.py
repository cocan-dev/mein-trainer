# The routes: the places each one goes through, in order, as (lat, lon). The road between two places is found in
# OpenStreetMap, so a place only has to be near the road meant.
#
#   km      the usual or intended length, to compare with what was traced
#   reach   how far from the straight line between two places the road may stray, in metres
#   kinds   the kinds of road taken, when not the usual ones
#   marks   words in the name or number of the road to stay on
#   island  trace from end to end of the island of this name; no places needed
#   level   how far the heights are smoothed, in metres each way; more for flat country, where trees and buildings
#           in the elevation model would otherwise become small climbs
ROADS = 'primary|primary_link|secondary|secondary_link|tertiary|tertiary_link|unclassified|residential|living_street'

ROUTES = [
    dict(id='danube-island', name='Danube Island', km=20, island='Donauinsel', level=300,
         kinds='cycleway|path|service|track|unclassified|residential|tertiary', places=[]),
    dict(id='roubaix', name='Paris–Roubaix finale', km=60, reach=1500, level=250,
         kinds=ROADS + '|track', places=[
             (50.4720, 3.2440),  # Orchies
             (50.4740, 3.1490),  # Bersée
             (50.4800, 3.1020),  # Mons-en-Pévèle
             (50.5020, 3.1060),  # Mérignies
             (50.5390, 3.0850),  # Avelin
             (50.5380, 3.1290),  # Ennevelin
             (50.5250, 3.1750),  # Templeuve
             (50.5690, 3.2150),  # Cysoing
             (50.5620, 3.2440),  # Bourghelles
             (50.5940, 3.2580),  # Camphin-en-Pévèle
             (50.5960, 3.2130),  # Carrefour de l'Arbre
             (50.5920, 3.2060),  # Gruson
             (50.6550, 3.1890),  # Hem
             (50.6785, 3.2050),  # Roubaix velodrome
         ]),
    dict(id='venice-jesolo', name='Venice–Jesolo', km=90, reach=2000, level=300, places=[
        (45.5060, 12.6420),  # Lido di Jesolo
        (45.5330, 12.6440),  # Jesolo
        (45.5800, 12.6790),  # Eraclea
        (45.6860, 12.7010),  # Torre di Mosto
        (45.6850, 12.6390),  # Ceggia
        (45.6310, 12.5660),  # San Donà di Piave
        (45.6640, 12.5330),  # Noventa di Piave
        (45.6790, 12.4950),  # Zenson di Piave
        (45.6490, 12.5080),  # Fossalta di Piave
        (45.6200, 12.4560),  # Meolo
        (45.5560, 12.4450),  # Portegrandi
        (45.5750, 12.5600),  # Caposile
        (45.5330, 12.6440),  # Jesolo
        (45.5060, 12.6420),  # Lido di Jesolo
    ]),
    dict(id='san-remo', name='Milan–San Remo finale', km=27, reach=1500, level=200, marks=['SP47', 'SP77', 'SS1'], places=[
        (43.8555, 7.9640),  # San Lorenzo al Mare
        (43.8595, 7.9370),  # Costarainera
        (43.8505, 7.9300),  # Cipressa
        (43.8431, 7.9157),  # the road down
        (43.8380, 7.8920),  # Santo Stefano al Mare
        (43.8335, 7.8510),  # Arma di Taggia
        (43.8190, 7.8150),  # foot of the Poggio
        (43.8235, 7.8010),  # Poggio
        (43.8175, 7.7745),  # Via Roma, San Remo
    ]),
    dict(id='flanders', name='Flanders cobbled hills', km=60, reach=1500, level=80, places=[
        (50.8450, 3.6050),  # Oudenaarde
        (50.8690, 3.6620),  # Molenberg
        (50.7960, 3.7450),  # Brakel
        (50.8110, 3.6420),  # Taaienberg
        (50.7610, 3.6150),  # Kruisberg
        (50.7870, 3.5180),  # Berchem
        (50.7720, 3.5250),  # Oude Kwaremont
        (50.7710, 3.5460),  # Paterberg
        (50.8080, 3.5780),  # Koppenberg
        (50.8450, 3.6050),  # Oudenaarde
    ]),
    dict(id='zell-am-see', name='Zell am See', km=90, reach=2500, level=120, places=[
        (47.3250, 12.7960),  # Zell am See
        (47.4260, 12.8480),  # Saalfelden
        (47.4060, 12.9000),  # Maria Alm
        (47.4110, 12.9750),  # Hinterthal
        (47.4060, 12.9000),  # Maria Alm
        (47.4260, 12.8480),  # Saalfelden
        (47.3640, 12.8000),  # Maishofen
        (47.3910, 12.6370),  # Saalbach
        (47.3730, 12.5700),  # beyond Hinterglemm
        (47.3910, 12.6370),  # Saalbach
        (47.3640, 12.8000),  # Maishofen
        (47.3250, 12.7960),  # Zell am See
    ]),
    dict(id='sella-ronda', name='Sella Ronda', km=53, reach=2000, level=250, places=[
        (46.5500, 11.8740),  # Corvara
        (46.5500, 11.8090),  # Passo Gardena
        (46.5330, 11.7610),  # below Passo Sella
        (46.5085, 11.7670),  # Passo Sella
        (46.4890, 11.7780),  # turn for Passo Pordoi
        (46.4880, 11.8120),  # Passo Pordoi
        (46.4975, 11.8750),  # Arabba
        (46.5200, 11.8740),  # Passo Campolongo
        (46.5500, 11.8740),  # Corvara
    ]),
    dict(id='maratona', name='Maratona dles Dolomites', km=106, reach=2000, level=250, places=[
        (46.5500, 11.8740),  # Corvara
        (46.5200, 11.8740),  # Passo Campolongo
        (46.4975, 11.8750),  # Arabba
        (46.4880, 11.8120),  # Passo Pordoi
        (46.4890, 11.7780),  # turn for Passo Sella
        (46.5085, 11.7670),  # Passo Sella
        (46.5330, 11.7610),  # turn for Passo Gardena
        (46.5500, 11.8090),  # Passo Gardena
        (46.5500, 11.8740),  # Corvara
        (46.5200, 11.8740),  # Passo Campolongo
        (46.4975, 11.8750),  # Arabba
        (46.4780, 11.9500),  # Pieve di Livinallongo
        (46.5190, 12.0090),  # Passo Falzarego
        (46.5325, 11.9880),  # Passo Valparola
        (46.5720, 11.9330),  # San Cassiano
        (46.5840, 11.9020),  # La Villa
        (46.5500, 11.8740),  # Corvara
    ]),
]
