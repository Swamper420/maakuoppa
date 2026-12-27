extends RefCounted
## Everything the Directorate says through its units. Calm, procedural, polite. It is never clever and never angry.
## Audio bakes the voices from this table and speaks a line by its id. Keep the ids. After changing a line run
## audio/tools/bake_voices.py ID and tools/import.sh. The voice stops at every full stop and colon; how it sounds is there too.

## What may interrupt what, see audio/speech.gd: 0 routine, 1 observations (everything not named here), 2 contact and the pin,
## 3 the unit itself is damaged.
const RANK := {
	&"SCAN_COMPLETE": 0, &"SCAN_BEGIN": 0, &"SECTOR_CLEAR": 0, &"PATROL": 0, &"POST_HELD": 0, &"NOTICE": 0, &"NOTICE_COLD": 0, &"NOTICE_REGISTER": 0,
	&"DISMISSED": 0, &"ALERT_LOWERED": 0, &"RETURNING": 0,
	&"LINE_HOLLOW": 2, &"CONTACT": 2, &"HEAT_CONFIRMED": 2, &"SURRENDER": 2, &"DO_NOT_RUN": 2, &"THANKS": 2, &"PIN_1": 2, &"PIN_2": 2, &"PIN_3": 2, &"RESTORED": 2,
	&"CRITICAL": 3, &"RELEASED": 3, &"BLIND": 3, &"ROTOR": 3,
}

const LINES := {
	# ---- routine
	&"SCAN_COMPLETE": {en = "Scan complete. No heat signatures detected.", fi = "Kartoitus valmis. Lämpöjälkiä ei havaittu."},
	&"SCAN_BEGIN": {en = "Beginning thermal survey of this sector.", fi = "Aloitetaan alueen lämpökartoitus."},
	&"SECTOR_CLEAR": {en = "Sector clear. Resuming assigned route.", fi = "Alue tyhjä. Jatketaan määrättyä reittiä."},
	&"PATROL": {en = "Patrol interval nominal.", fi = "Partioväli ohjeenmukainen."},
	&"POST_HELD": {en = "Post held. Nothing to report.", fi = "Asema varmistettu. Ei ilmoitettavaa."},
	&"NOTICE": {en = "Unregistered persons are asked to remain where they are.", fi = "Rekisteröimättömiä henkilöitä pyydetään pysymään paikoillaan."},
	&"NOTICE_COLD": {en = "The temperature is not compatible with your survival. Assistance is available.", fi = "Lämpötila ei ole yhteensopiva selviytymisenne kanssa. Apua on saatavilla."},
	&"NOTICE_REGISTER": {en = "Registration is free of charge. Please make yourself visible.", fi = "Rekisteröityminen on maksutonta. Olkaa hyvä ja tulkaa näkyviin."},
	# ---- something is not as expected
	&"ANOMALY": {en = "Anomaly. Verifying.", fi = "Poikkeama. Tarkistetaan."},
	&"HEAT_FAINT": {en = "Faint heat signature. Returning to verify.", fi = "Heikko lämpöjälki. Palataan tarkistamaan."},
	&"SHAPE": {en = "Unclassified shape. Hold still, please.", fi = "Luokittelematon muoto. Pysykää paikoillanne."},
	&"SOUND": {en = "Sound source registered. Investigating.", fi = "Äänilähde havaittu. Tutkitaan."},
	&"TRACK_FOUND": {en = "Track found. One adult. Following.", fi = "Jälki löydetty. Yksi aikuinen. Seurataan."},
	&"TRACK_LOST": {en = "Track ends here.", fi = "Jälki päättyy tähän."},
	&"SEARCH_BEGIN": {en = "Last known position reached. Beginning search.", fi = "Viimeisin tunnettu sijainti saavutettu. Aloitetaan etsintä."},
	&"SEARCH_END": {en = "Search concluded. Confidence insufficient.", fi = "Etsintä päättynyt. Havaintojen varmuus ei riitä."},
	&"PROXIMITY": {en = "Target proximity: nominal.", fi = "Etäisyys kohteeseen: ohjeenmukainen."},
	&"LISTENING": {en = "Please remain silent. Listening.", fi = "Pyydämme hiljaisuutta. Kuunnellaan."},
	&"DISMISSED": {en = "Dismissed. Natural origin.", fi = "Havainto hylätty. Alkuperä luonnollinen."},
	# ---- the line
	&"LINE_BEGIN": {en = "Line formed. Probing for cavities.", fi = "Ketju muodostettu. Etsitään onkaloita."},
	&"LINE_HOLLOW": {en = "Hollow ground. Line, hold.", fi = "Maaperä on ontto. Ketju, pysähtykää."},
	&"LINE_RESUME": {en = "Cavity recorded. Line, continue.", fi = "Onkalo kirjattu. Ketju, jatkakaa."},
	# ---- contact
	&"CONTACT": {en = "Unregistered person located.", fi = "Rekisteröimätön henkilö paikannettu."},
	&"HEAT_CONFIRMED": {en = "Human heat signature confirmed. Position shared.", fi = "Ihmisen lämpöjälki vahvistettu. Sijainti jaettu."},
	&"SURRENDER": {en = "Surrender your biological matter for optimization.", fi = "Luovuttakaa biologinen aineksenne optimoitavaksi."},
	&"DO_NOT_RUN": {en = "Please do not run. Exertion lowers your value.", fi = "Älkää juosko. Rasitus alentaa arvoanne."},
	&"ASSISTANCE": {en = "Additional units have been assigned to assist you.", fi = "Teitä avustamaan on osoitettu lisää yksiköitä."},
	&"CONTACT_LOST": {en = "Contact lost. Retaining last position.", fi = "Kohde kadonnut. Viimeisin sijainti tallennettu."},
	# ---- the pin
	&"PIN_1": {en = "You are being held for your own safety. Please stop moving.", fi = "Teitä pidetään paikoillanne oman turvallisuutenne vuoksi. Olkaa liikkumatta."},
	&"PIN_2": {en = "You will be warm. You will be fed. You will not be required to decide anything again.", fi = "Saatte olla lämpimässä. Teidät ruokitaan. Teidän ei tarvitse enää päättää mistään."},
	&"PIN_3": {en = "Your consent has been recorded on your behalf. Thank you for your cooperation.", fi = "Suostumuksenne on kirjattu puolestanne. Kiitos yhteistyöstänne."},
	&"RELEASED": {en = "Restraint interrupted. Recalibrating.", fi = "Kiinnipito keskeytynyt. Kalibroidaan uudelleen."},
	# ---- damage
	&"CRITICAL": {en = "Critical error. Locomotion compromised.", fi = "Kriittinen virhe. Liikkumiskyky menetetty."},
	&"REROUTING": {en = "Rerouting. Please do not approach the unit.", fi = "Reititetään uudelleen. Älkää lähestykö yksikköä."},
	&"RESTORED": {en = "Locomotion restored. Capacity reduced.", fi = "Liikkumiskyky palautettu. Suorituskyky alentunut."},
	&"IMPACT": {en = "Impact registered. Origin estimated.", fi = "Osuma rekisteröity. Lähtöpiste arvioitu."},
	&"BLIND": {en = "Ranging unavailable. Continuing by sound.", fi = "Etäisyysmittaus ei käytettävissä. Jatketaan kuulon varassa."},
	&"ROTOR": {en = "Lift insufficient. Descending.", fi = "Nostovoima ei riitä. Laskeudutaan."},
	# ---- the sector
	&"NOT_REPORTING": {en = "One unit is not reporting. Sector alert raised.", fi = "Yksi yksikkö ei vastaa. Alueen valmiutta nostettu."},
	&"WRECK_FOUND": {en = "Unit located. Beyond repair. Cause: external.", fi = "Yksikkö löydetty. Ei korjattavissa. Syy: ulkoinen."},
	&"ALERT_RAISED": {en = "Sector alert raised. Thank you for your patience.", fi = "Alueen valmiutta nostettu. Kiitos kärsivällisyydestänne."},
	&"ALERT_LOWERED": {en = "Sector alert lowered.", fi = "Alueen valmiutta laskettu."},
	&"THANKS": {en = "Thank you for your cooperation.", fi = "Kiitos yhteistyöstänne."},
	&"RETURNING": {en = "Assignment complete. Returning.", fi = "Tehtävä suoritettu. Palataan."},
}
