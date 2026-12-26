# Offene Regeln

Hier steht, was die Regeln der Lehnszeit (Fassung 0.1) offen lassen und was der Kern dafür annimmt. Zahlen liegen in
`data/lehnszeit/` und lassen sich ohne Programmänderung verstellen. „Abweichung“ heißt: anders als der Wortlaut der Regeln.

## Bitte entscheiden

1. **Kleingeld.** Gerechnet wird in Pfennig, 12 Pfennig sind ein Groschen. Mit ganzen Groschen wären Milch und Korn nicht zu bepreisen.
2. **Pacht.** Der Grundzins liegt bei 7½ Groschen je Stück Land und Jahr, am Anfang also 60 Groschen. Zusammen mit dem Zehnten ist das
   mehr als das belegte Fünftel bis Drittel des Ertrags. Mit weniger Zins wird reiner Ackerbau im Spiel schnell reich.
3. **Milch und Mist im Überfluss.** Kühe sind auch ohne Handel nützlich. Ob eine große Herde stärker gebremst werden soll, etwa durch
   eine begrenzte Sommerweide, ist eine Regelfrage und hier nicht eingebaut.
4. **Scheinverkäufe.** Zwei Höfe können sich Kühe für einen Pfennig zuschieben. Die Regeln verbieten es nicht, der Kern auch nicht.
   Computerhöfe tun es nicht.

## Nachts entschieden

Diese Punkte lassen die Regeln offen. Entschieden ist die einfachste Lösung in ihrem Geist, alles bleibt änderbar.

- **Schwund bei kaputten Gebäuden:** Ein beschädigter Speicher oder Schober kostet 5 Prozentpunkte mehr je Runde, ein baufälliger 10. Ein Zehntel mehr
  als sonst merkte niemand, zehn bis zwanzig Punkte wären zu hart. Ein ausgebauter Speicher verliert auch beschädigt nichts.
- **Aufträge unter Freunden:** Ansehen und Erfahrung gibt es bei Zetteln von Höfen nur, wenn die Ware beim Aushängen mindestens 5 Groschen
  Tageswert hat (`own_value_min`). Das Geld fließt immer, die Strafe fürs Platzen gilt immer.

- **Lagern (Regel 7):** Jahreszeitenpreise von Roggen [120,112,84,98] auf [165,104,70,118] und von Hafer [118,110,86,98] auf [162,104,72,117]
  (Frühling, Sommer, Herbst, Winter). 40 Scheffel vom Herbst bis zum Frühling brachten vorher -4 % nach Schwund, jetzt +11 bis +15 %.
  In 300 Partien: Pleiten 117 → 98 von 1200, mittleres Vermögen rund 100 Gr höher, Siege Geizhals 31,7 → 39,3 %, Zocker 4,3 → 3,7 %,
  Kuhnärrin 27,7 → 25,0 %, Abergläubischer 36,3 → 32,0 %.

- **Pleite als Geschäft:** Vor der Verwandtschaft werden Kühe über dem Anfangsbestand (2) notverkauft, zu 60 % des Werts, die billigsten zuerst.
  Decken sie die Schulden, ist es keine Pleite (`CLOSE_FORCED_SALE`). Der Trick „alles in Kühe vor Martini“ brachte vorher im Mittel über 40
  Startwerte 726 Pf mehr Vermögen als ehrliches Wirtschaften, jetzt 42 Pf (besser noch in 24 von 40). **Offen:** Der Rest kommt daher, dass die
  Verwandtschaft 40 Gr gibt, mehr als manchem ehrlichen Hof nach dem Zins bleibt. Außerdem bleiben die zwei wertvollsten Kühe, wer vorher
  billige gegen teure tauscht, behält die teuren. In 300 Partien sanken die Pleiten dadurch von 98 auf 87 von 1200.

- **Erfahrung aus Ware:** Zählt erst, wenn der Verkauf mehr eingebracht hat, als vorher für dieselbe Ware beim Markt ausgegeben wurde. Sonst gäbe
  Hin- und Herhandeln Erfahrung.
- **Erfahrung aus Vieh:** Nur über dem höchsten Preis, der je für diese Kuh bezahlt wurde. Kühe vom Spielstart und geborene zählen mit ihrem Wert als bezahlt.
- **Meisterstück** kostet keinen eigenen Punkt. **Umlernen** setzt alle Punkte zurück.
- **Gute Kinderstube:** Der Erbe bekommt je Stufe einen Punkt extra.
- **Handschlag** wirkt auf das nächste Gegengebot, **Kuhflüsterer** auf jedes Angebot, **Alle Mann** macht die Ernte dieses Sommers ohne Arbeitstage.
- **Abgesprochene Aufträge** zwischen befreundeten Höfen können weiter etwa 10 Erfahrung je Runde bringen.
- **Kühe geben weniger:** Vernachlässigte oder hungrige Kühe geben ein Drittel der Milch.

- **Familie, Ansehen:** Je volle 10 Punkte über oder unter 50, zur 50 hin gerundet (59 und 41 ändern nichts). Lehre und Krug rechnen gleich.
- **Anzeigen:** Aus jeder Mitgift-Stufe höchstens eine, Reihenfolge gewürfelt. „15 Gr“ sind 180 Pfennig. Ein Kalb ist unter dem Erwachsenenalter.
- **Flunkern im Krug:** Der Bonus gilt auch, wenn es auffliegt; nur das Ansehen sinkt. Ein Korb kostet 1 Ansehen.
- **Kinder:** Der Wurf kommt jeden Frühling, solange verheiratet. Kleine essen halb, Erwachsene voll, Lehrlinge außer Haus gar nicht.
- **Lehre:** Ein Versuch je Kind und Runde, ein Kind je Meister. Lehrgeld zahlt nur, wer genommen wird, den Umschlag auch ohne Zusage.
  „Amt“ ist die vierte Lehrstelle.
- **Helfer** arbeiten, wenn ihr Hof den Zug beendet, mit denselben Zügen und Arbeitstagen wie ein Mensch. Ohne eigenen Plan drehen sie
  Roggen, Hafer, Brache. Die Zimmerlehre lässt den Grundzins in der Kasse, die Kontorlehre Essen, Saat und Winterheu im Speicher.
- **Tod** trifft nur, wer den Hof führt: Husten, dann Bett, dann erst der Tod. Partner und Mudder sterben nicht. Alter beim Start 36 bis 44.
- **Erbe:** Jedes Kind kann es werden, auch ein kleines. Bis zur Wahl geht kein anderer Zug. Wer mitten aus der Lehre kommt, hat nichts gelernt.
  Der verwitwete Partner arbeitet als zweite Kraft weiter.
- **Tod ohne Kinder:** Der Hof fällt nicht. Ein entfernter Neffe oder eine Nichte übernimmt sofort, ohne Wahl und ohne Gelerntes, im Alter wie
  beim Start. Die beste Kuh geht trotzdem an den Lehnsherrn. Das ersetzt „kein Erbe ist ein erlaubter Ausgang“; ein Spielende allein durch
  Würfelpech soll es nicht geben.

- **Heusparer** wirkt auf den Bedarf des ganzen Stalls, bevor gefüttert wird.
- **Kälberglück:** +5 Punkte je Stufe nur zur Kalbzeit im Frühling. Mit 2 Punkten rund 51 statt 42 % Kälber im Jahr; in allen Jahreszeiten
  wären es 64 % gewesen.

- **Baumgarten** trägt ab 12 Runden nach dem Pflanzen. **Spinnrad** erst, wenn Mudder auf dem Altenteil ist. Jede Sache einmal je Hof.
- **Bienen** bekommen die 2 Gr mehr, sobald ein Baumgarten steht, auch ein junger.
- **Fuchs:** 10 % je Runde, dann fällt der Ertrag dieser Runde aus. Eike holt er nie.
- **Gänse** zahlen beim Herbstabschluss vor dem Grundzins. **Räumen** gibt kein Geld zurück.

- **Zocker (offen, Stand 26.12. nachmittags):** 6,0 ±2,7 % Siege, 1057 Gr, 2,7 % Pleiten (300 Partien), Ziel mindestens 12 %. Belegte Ursache für
  einen Teil des Rückstands: Er trickste schon ab 35 % Erfolgsaussicht, wurde in acht Jahren im Mittel 2,5-mal erwischt, seine Gunst fiel auf 15
  (Geizhals 32) und er verlor die Landvergabe. Jetzt erst ab 60 %: paarweise +122 ±32 Gr, +4,0 ±2,9 Punkte Siege. Weiterhin weniger Land
  (9,9 gegen 10,9) und Aufträge (28 gegen 36). Ohne Wirkung blieben Brache und seltener tricksen (je 50 Partien), davor Hauswunsch, eigene Zettel
  und Gesinde.
- **Hafer im Frühling:** 170 statt 162 Prozent vom Grundpreis, damit sich Lagern auch mit Computerhöfen lohnt.

- **Kontor zu stark (offen, Stand 26.12.):** Wer nie hingeht, hat im Mittel 197 ±62 Gr weniger (50 Partien, alle vier Höfe ohne Kontor;
  vor Stufen, Familie und Nebenbei 103 ±21). Ziel war, den Verlust etwa zu halbieren. Halbe Auftragsmengen probiert: 162 ±71 Gr, dabei Zocker
  mit 12 statt 6 % Pleiten. Kein klarer Gewinn, deshalb nichts geändert.
- **Abergläubische (offen):** nach der Zocker-Änderung 43,7 ±5,6 % Siege (300 Partien, vorher 48,7), Ziel höchstens 40. Häufigere Unglückstage
  (rounds_mod 13 → 5) brachten bei 50 Partien nichts (Siege 36 zu 36 %, Vermögen +36 ±61 Gr), deshalb nicht geändert.
- **Endstand 300 Partien:** Siege / Vermögen / Pleiten: Geizhals 25,7 % / 1272 Gr / 0,0 %, Zocker 6,0 % / 1057 Gr / 2,7 %, Kuhnärrin
  24,7 % / 1185 Gr / 3,3 %, Abergläubische 43,7 % / 1325 Gr / 2,7 %.

## Gesetzte Abläufe

- **Winterkorn am Anfang:** Zwei der sechs Felder tragen beim Start schon Roggen, sonst gäbe es im ersten Sommer keinen.
  Dazu liegen 14 Scheffel Roggen zum Essen und 20 Scheffel Hafer zum Säen im Speicher.
- **Wirkung am Rundenende:** Ernte, Heu und Milch liegen erst nach dem Abschluss im Lager. Milch muss in der Runde danach weg, der Rest verdirbt.
- **Ernte und Wetter:** Frühling und Sommer bringen je -1, 0 oder +1. Unter null ist das Jahr schlecht, bei null mittel, darüber gut.
  Im Sommer kennt man das Ergebnis schon beim Planen.
- **Boden** von 10 bis 75, Start 60. Der Ertrag ist Boden + 40 Prozent. Ein bestelltes Jahr kostet 6, eine Brache bringt 12, Mist 3.
  Zwei Ernten und eine Brache heben sich damit genau auf. Mist gibt es 1 Fuhre je Kuh und Jahreszeit, ein Feld braucht 6.
- **Kein Markttag mehr:** Die Regeln nennen ihn nicht mehr, und Handeln kostet keine Arbeitstage. Beim Warenhandel gibt es deshalb nur
  noch einen Preis: Verkauf zu 100, Kauf zu 106 Prozent des Tagespreises.
- **Auswahl:** Je Hof im Dorf stehen im Frühling 1, im Herbst 2, sonst eine halbe Kuh auf dem Viehmarkt, dazu alles, was Höfe anbieten.
- **Angaben:** Alter, Milch und Gesundheit stehen als feste Stufen da. Gut die Hälfte gilt nur „laut Verkäufer“ und ist je nach Händler
  geschönt. Alles andere stimmt. Höfe können nur Macken verschweigen, nicht bei den Zahlen flunkern.
- **Genauer ansehen** zeigt alle vier Werte auf einmal enger, auch das Gemüt, und findet Macken mit deren eigener Wahrscheinlichkeit.
  Es geht mehrmals, jedes Mal für einen Arbeitstag.
- **Gegengebot:** Unverschämt ist weniger als 75 Prozent des niedrigsten Preises. Der Verkäufer merkt sich das ein wenig.
- **Preis am Viehmarkt:** 68 Prozent des Werts für die Kuh, die man bringt. Kein Händler geht beim Verkauf unter 69 Prozent des wahren
  Werts, bei bester Beziehung noch einige Prozent weniger. Blind kaufen und weiterverkaufen bringt darum Verlust.
- **Beziehung:** Gutes Ansehen und gute Geschäfte senken den genannten und den niedrigsten Preis der Händler um einige Prozent.
- **Angebote von Höfen** bleiben über die Runden stehen, bis jemand kauft oder der Hof sie zurückzieht. Solange kann die Kuh weiter Milch geben.
- **Eingewöhnen:** Nach dem ersten Abschluss kennt man eine gekaufte Kuh genau. Vorher lässt sie sich nicht weiterverkaufen.
- **Flunkern gegenüber Höfen:** Der Käufer merkt eine verschwiegene Macke immer beim nächsten Abschluss und trägt sie nach. Mit 50 Prozent
  erzählt er es herum, das kostet 7 Ansehen. Hat er die Macke vor dem Kauf selbst entdeckt, passiert nichts. Der Viehmarkt fragt nicht nach.
- **Gedächtnis der Händler und Höfe** verblasst um einen Punkt je Jahreszeit.
- **Kälber:** Die Hälfte sind Bullen, die der Schlachter sofort für 5 Groschen holt. Kuhkälber brauchen halb so viel Heu und keine Pflege.
- **Gesinde** wird im Herbst eingestellt, arbeitet ab Winter vier Jahreszeiten und bekommt den Lohn je Jahreszeit. Wer jemanden behalten will, stellt ihn neu ein.
- **Frondienst:** 2 Tage im Sommer, 3 im Herbst. Freikaufen kostet 14 Pfennig je Tag, Vergessen das Anderthalbfache und 10 Gunst.
- **Neues Land:** Im Winter vergibt der Lehnsherr je 4 Höfe ein Stück für 30 Groschen. Gunst entscheidet, dazu etwas Zufall. Danach sinkt die Gunst um 15.
- **Pleite:** Wer am Abschluss im Minus ist, verkauft erst seine Vorräte zu 70 Prozent. Reicht das nicht, kommt die nächste Stufe:
  40 Groschen von der Verwandtschaft, dann Pfändung zu 60 Prozent des Werts, dann ist der Hof weg. Die Stufen gelten für die ganze Partie.
- **Reihenfolge:** Der Anfang rückt jede Runde einen lebenden Hof weiter, bei gerader Zahl (ab vier) zum Jahreswechsel zwei. Sonst hätte bei
  vier Höfen jeden Herbst derselbe die erste Wahl auf dem Viehmarkt. Leben nur noch zwei, wechseln sie sich streng ab. Dann beginnt im Herbst
  immer derselbe: Beides zugleich (nie zweimal hintereinander, Herbst wechselnd) geht zu zweit nicht.
- **Sieger:** Lebende Höfe stehen immer vor gefallenen. Unter Gefallenen gewinnt, wer später fiel. Fallen alle, gibt es keinen Sieger
  (`GAME_OVER_NOBODY`). Gleichstand: erst Ansehen, dann Hofnummer.
- **Gerüchte:** Der Ruck eines Gerüchts wirkt beim nächsten Abschluss, also nachdem man es gelesen hat.
- **Entdeckte Macken** bleiben gemerkt, solange dieselbe Kuh angeboten wird, die engeren Spannen verfallen je Runde. Wird das Angebot
  zurückgezogen und neu eingestellt, ist auch die Macke vergessen.
- **Startwert** höchstens 999999 (auch im Minus), wie in der Bedienung.
- **Hofwertung:** Vermögen in Pfennig (Geld, Vorräte zu 80 Prozent, Vieh, 20 Groschen je Stück Land) plus 1 Groschen je Punkt Ansehen.
- **Der Vogt** kommt im Herbst, bevor man die Runde beendet. Gezahlt wird wie bisher beim Abschluss, dann ist auch der Erlös des Herbstes da.
- **Nachlass und Strafe:** schlechtes Jahr 40, versteckte Kuh 55, Schinken 35 Prozent weniger Zins. Der Schinken kostet immer 4 Groschen.
  Die Strafe ist anderthalbmal so hoch wie der Nachlass, der durchgehen sollte. Dazu sinkt die Gunst um 15, und das Misstrauen steigt.
- **Einflüsse auf die Chance:** Ansehen +1 je 5 Punkte über 50 (darunter weniger), Misstrauen −1 je 2 Punkte, dieselbe Masche −15 je Merker,
  „schlechtes Jahr“ +25 nach schlechter und −25 nach guter Ernte. Unter 5 und über 95 Prozent geht es nie.
- **Vergessen:** Misstrauen sinkt um 10 im Jahr. Eine Masche setzt zwei Merker, jedes Jahr verschwindet einer.
- **Laden und neu wählen:** Dieselbe Antwort geht nach dem Laden wieder gleich aus, sonst wäre die Partie nicht nachspielbar. Jede andere
  Antwort hat ihren eigenen Wurf, aus dem einen lässt sich nichts über die anderen lernen. Vorhersagen lässt sich nichts, wer aber lädt,
  weiß danach, wie diese eine Antwort ausgeht.
- **Bester Züchter:** Wert der sechs besten Tiere in Groschen.
- **Spielstände** aus fremder Hand: Die Form wird geprüft, damit nichts abstürzt. Ob jemand sein Geld im Editor verdoppelt hat, sieht der Kern nicht.
- **Verfall:** Jedes Gebäude hat seine eigene Uhr, alle 10 bis 14 Runden geht es eine Stufe abwärts. Bei einem Herbststurm trifft es jedes
  Gebäude mit 25 Prozent zusätzlich. Die Regel nennt für den Sturm keine Zahl.
- **Folgen des Zustands:** „0, 10, 20 % weniger Milch“ gilt für abgenutzt, beschädigt und baufällig. Jedes baufällige Gebäude kostet für sich 1 Ansehen.
- **Kuhstall 2:** Kühe werden halb so oft krank. Die Regel sagt nur „seltener“.
- **Bauen:** Geld und Arbeitstage gehen beim Auftrag weg. Der Abschluss dieser Runde rechnet noch mit dem alten Gebäude, danach steht das neue und ist heil.
  Solange das Gerüst steht, wird dort nicht geflickt.
- **Flicken** macht ein Gebäude in einem Gang wieder gut, egal wie weit es herunter war.
- **Haupthaus:** Die 5 Ansehen gibt es einmal, wenn es fertig ist. Bessere Chancen bei der Partnersuche kommen mit der Familie.
- **Wertung:** Ausrüstung und Ausbau zählen nicht zum Vermögen, im Kontor hinterlegtes Geld schon.
- **Zettel aus dem Dorf** hängen eine Jahreszeit, immer drei verschiedene Waren, egal wie viele Höfe mitspielen. Mengen, Fristen und Häufigkeit
  stehen in `contracts.json`; die Regel nennt dafür keine Zahlen.
- **Frist:** Bis zum Ende der genannten Jahreszeit darf geliefert werden.
- **Gesuchte Kuh:** ausgewachsen, richtige Farbe, höchstens so alt wie genannt (volle Jahre). Der Tagespreis ist der Wert einer durchschnittlichen Kuh,
  die passt. Wie beim Viehmarkt muss sie sich erst eingelebt haben, eine frisch gekaufte geht also erst nächste Runde.
- **Teillieferungen** liegen im Kontor. Platzt der Auftrag, bekommt auch der Hof die Ware nicht, der den Zettel ausgehängt hat, nur sein Geld zurück.
- **Eigene Zettel** gibt es für Waren, nicht für Kühe, mit höchstens drei Jahreszeiten Frist. Solange ihn keiner hat, darf man ihn abnehmen.
- **Pleite und Kontor:** Bevor Vorräte verkauft werden, kommt ein eigener freier Zettel ab. Fällt ein Hof, platzen seine angenommenen Aufträge.
  Hat jemand seinen Zettel angenommen, gilt der weiter und wird aus dem hinterlegten Geld bezahlt.
