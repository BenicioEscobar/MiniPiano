#include <math.h> 

//pines y notas musicales PT1
struct  Tecla {
  int pin;
  int frecuencia; 
  bool estadoAnterior;
  unsigned long ultimoCambio;
};
struct Nodo {
  int frecuencia;          
  unsigned long duracion;  
  Nodo* siguiente;         // estructura para la grabación
};
Nodo *inicio= nullptr; // puntero a la primer lista
Nodo *fin= nullptr; // puntero al final de la lista 
unsigned long inicioSilencio=0;
unsigned long inicioNota=0;
const int pinBuzzer=4;
Tecla piano[8] = {
  {27, 262, false, 0},
  {26, 294, false, 0},
  {25, 330, false, 0},
  {33, 349, false, 0},
  {23, 392, false, 0},
  {21,  440, false, 0},
  {22, 523, false, 0},
  {19, 494, false, 0}
}; //estructura declarada del piano para las teclas
// iniciamos tiempos para el debounce PT2

const unsigned long rebounce=50;

// --- AGREGADO TP9: variables para la loopera 4/4 ---
const int NUM_PULSOS_TAP = 4;
bool modo4x4Activo = false;
bool compasCerrado = false;
double duracionPulsoMs = 500.0;         // 120 BPM por defecto (1 negra = 500 ms)
bool grabandoCompas = false;
unsigned long inicioCompas = 0;
unsigned long duracionCompas4x4 = 2000; // 4 negras = 2000 ms

void setup() {
  Serial.begin(115200);
  
  for (int i = 0; i < 8; i++) {
    pinMode(piano[i].pin, INPUT_PULLUP); //Iniciamos pulsadores (teclas) PT1
  }
}

void loop() {
  for (int i = 0; i < 8; i++) {
    bool estadoActual = (digitalRead(piano[i].pin) == LOW); //si la tecla está en low, es true(esta siendo presionada) logica pullup
    if (estadoActual!=piano[i].estadoAnterior && millis()-piano[i].ultimoCambio>=rebounce) // la tecla esta siendo pulsada
    {
      piano[i].ultimoCambio=millis();
      // debounce para los botones, se asegura que el boton fue pulsado o soltado y que el tiempo que haya sido pusado sea mayor a 0,05 seg
      if (estadoActual == true && piano[i].estadoAnterior == false) {
        if (inicioSilencio>0) {  
          unsigned long duracionSilencio=millis()-inicioSilencio; 
          agregarNodo(0,duracionSilencio);
          Serial.print("Silencio,");
          Serial.println(duracionSilencio);
        }
        tone(pinBuzzer, piano[i].frecuencia);
        inicioNota=millis(); // iniciamos la cuenta de duracion de la nota, y contamos el silencio de la nota anterior
      } 
      else if (estadoActual == false && piano[i].estadoAnterior == true) // la tecla dejo de ser pulsada
      {
        unsigned long duracionNota=millis()-inicioNota;
        noTone(pinBuzzer);
        agregarNodo(piano[i].frecuencia,duracionNota);
        Serial.print(i);
        Serial.print(",");
        Serial.println(duracionNota); // corregido a println para mantener compatibilidad con Processing
        inicioSilencio=millis(); // iniciamos la cuenta de duracion del silencio y contamos la duracion de la nota anterior
        compasCerrado = false;   // --- AGREGADO TP9 ---
      }
      piano[i].estadoAnterior = estadoActual; // Guarda el estado para la próxima vuelta
    }
  }
  // --- Disparo automatico al completarse 1 compas 4/4 ---
  if (grabandoCompas && (millis() - inicioCompas >= duracionCompas4x4)) {
    grabandoCompas = false;

    // Si justo tenias una tecla apretada al cerrar el compas, la cerramos prolijo
    for (int i = 0; i < 8; i++) {
      if (piano[i].estadoAnterior == true) {
        unsigned long duracionNota = millis() - inicioNota;
        noTone(pinBuzzer);
        agregarNodo(piano[i].frecuencia, duracionNota);
        Serial.print(i);
        Serial.print(",");
        Serial.println(duracionNota);
        piano[i].estadoAnterior = false;
      }
    }

    if (inicio != nullptr) {
      loopearMelodia(); // cierra el silencio restante y arranca el loop solo
    } else {
      Serial.println("No se toco ninguna nota en el compas.");
    }
  }
  if (Serial.available() > 0) {
    char comando = Serial.read();
    if (comando == 'p') {
      reproducirMelodia();
    } else if (comando == 'b') {
      borrarMelodia();
    } else if (comando == 'l') {
      loopearMelodia();
    } else if (comando == 't') { // --- AGREGADO TP9 ---
      calibrarTempo4x4();
    } else if (comando == 'c') { // --- AGREGADO TP9 ---
      iniciarGrabacion4x4();
    }
  }
}

void agregarNodo (int frecuencia, unsigned long duracion) {
  Nodo *nuevo=new Nodo {frecuencia, duracion, nullptr}; // cada nodo es una tecla siendo pulsada o no 
  if(inicio==nullptr){
    inicio=nuevo;
    fin=nuevo; //si no hay nodos anteriores, es el primero y el último
  } else {
    fin->siguiente=nuevo;
    fin = nuevo;
  }
}

void reproducirMelodia () {
  Nodo *aux=inicio;
  while (aux != nullptr) {
    if (aux->frecuencia > 0) {
      tone(pinBuzzer, aux->frecuencia);
    } else {
      noTone(pinBuzzer);
    }
    delay(aux->duracion);
    aux=aux->siguiente;
  }
  noTone(pinBuzzer); 
}

void borrarMelodia() {
  while (inicio != nullptr) {
    Nodo* aux = inicio;
    inicio = inicio->siguiente;
    delete aux;
  }
  fin = nullptr;
  inicioSilencio = 0;
  compasCerrado = false; // --- AGREGADO TP9 ---
  Serial.println("Melodia borrada.");
}

void loopearMelodia() {
  if (inicio == nullptr) return; // Si no grabaste nada, sale directo

  // --- AGREGADO TP9: completa el silencio final para cerrar el compas 4/4 ---
  if (modo4x4Activo && !compasCerrado) {
    cerrarCompas4x4();
  }

  bool loopeando = true;
  Nodo* aux = inicio;

  while (loopeando) {
    if (aux->frecuencia > 0) {
      tone(pinBuzzer, aux->frecuencia);
    } else {
      noTone(pinBuzzer);
    }
    delay(aux->duracion);

    aux = aux->siguiente;
    if (aux == nullptr) {
      aux=inicio;    
    }

    if (Serial.available() > 0 && Serial.read() == 's') {
      loopeando=false;
    }
  }

  noTone(pinBuzzer);
}

// ============================================================================
// --- AGREGADO TP9: METODO DE MINIMOS CUADRADOS + LOOPERA 4/4 ---
// ============================================================================

void calibrarTempo4x4() {
  borrarMelodia();
  Serial.println("CALIBRACION 4/4: golpea 4 veces la tecla 0 (pin 27) al ritmo deseado...");

  unsigned long tiempos[NUM_PULSOS_TAP];
  int pulsos = 0;

  while (digitalRead(piano[0].pin) == LOW) {
    delay(10); // espera a que la tecla este suelta
  }

  bool estadoPrevio = false;
  unsigned long ultimoTap = 0;

  while (pulsos < NUM_PULSOS_TAP) {
    bool presionado = (digitalRead(piano[0].pin) == LOW);

    if (presionado != estadoPrevio && millis() - ultimoTap >= rebounce) {
      ultimoTap = millis();

      if (presionado == true) {
        tiempos[pulsos] = millis(); // guarda el tiempo antes de emitir el click
        pulsos++;

        tone(pinBuzzer, 880);
        delay(35);
        noTone(pinBuzzer);

        Serial.print("Pulso ");
        Serial.print(pulsos);
        Serial.print("/4 en t = ");
        Serial.print(tiempos[pulsos - 1] - tiempos[0]);
        Serial.println(" ms");
      }
      estadoPrevio = presionado;
    }
  }

  // Espera a soltar el 4to golpe para que loop() no lo tome como nota
  while (digitalRead(piano[0].pin) == LOW) {
    delay(10);
  }
  delay(rebounce);
  piano[0].estadoAnterior = false;
  piano[0].ultimoCambio = millis();

  // Calculo por Regresion Lineal por Minimos Cuadrados
  double sumX = 0.0, sumY = 0.0, sumXY = 0.0, sumX2 = 0.0;
  unsigned long t0 = tiempos[0];

  for (int i = 0; i < NUM_PULSOS_TAP; i++) {
    double x = (double)i;
    double y = (double)(tiempos[i] - t0);
    sumX  += x;
    sumY  += y;
    sumXY += x * y;
    sumX2 += x * x;
  }

  double denom = (NUM_PULSOS_TAP * sumX2) - (sumX * sumX);
  double m = ((NUM_PULSOS_TAP * sumXY) - (sumX * sumY)) / denom;
  double b = (sumY - m * sumX) / NUM_PULSOS_TAP;

  if (m < 250.0 || m > 2000.0) {
    Serial.println("Tempo fuera de rango (30-240 BPM). Envia 't' para reintentar.");
    return;
  }

  // Error Cuadratico Medio (RMSE) y Coeficiente de Determinacion (R^2)
  double mediaY = sumY / NUM_PULSOS_TAP;
  double ssRes = 0.0, ssTot = 0.0;

  for (int i = 0; i < NUM_PULSOS_TAP; i++) {
    double yReal = (double)(tiempos[i] - t0);
    double yEst  = m * i + b;
    double err   = yReal - yEst;
    ssRes += err * err;
    ssTot += (yReal - mediaY) * (yReal - mediaY);
  }

  double rmse = sqrt(ssRes / NUM_PULSOS_TAP);
  double r2   = (ssTot > 0.0) ? (1.0 - (ssRes / ssTot)) : 0.0;
  double bpm  = 60000.0 / m;
  double promedioSimple = (double)(tiempos[NUM_PULSOS_TAP - 1] - t0) / (NUM_PULSOS_TAP - 1);

  duracionPulsoMs = m;
  duracionCompas4x4 = (unsigned long)round(m * 4.0);
  modo4x4Activo = true;

  Serial.println("--- RESULTADOS MINIMOS CUADRADOS ---");
  Serial.print("Pendiente optima (m): "); Serial.print(m, 2); Serial.println(" ms/pulso");
  Serial.print("Promedio simple:      "); Serial.print(promedioSimple, 2); Serial.println(" ms/pulso");
  Serial.print("Ordenada (b):         "); Serial.print(b, 2); Serial.println(" ms");
  Serial.print("Tempo estimado:       "); Serial.print(bpm, 2); Serial.println(" BPM");
  Serial.print("Compas 4/4 (4*m):     "); Serial.print(duracionCompas4x4); Serial.println(" ms");
  Serial.print("Error RMSE:           "); Serial.print(rmse, 2); Serial.println(" ms");
  Serial.print("Coeficiente R^2:      "); Serial.println(r2, 4);

  iniciarGrabacion4x4();
}

void iniciarGrabacion4x4() {
  borrarMelodia();
  modo4x4Activo = true;
  unsigned long periodoPulso = (unsigned long)round(duracionPulsoMs);

  Serial.println("CUENTA REGRESIVA 4/4:");
  for (int golpe = 1; golpe <= 4; golpe++) {
    unsigned long tInicio = millis();
    int freqClick = (golpe == 1) ? 1046 : 660; // tiempo 1 mas agudo

    Serial.print("Pulso ");
    Serial.print(golpe);
    Serial.println("/4");

    tone(pinBuzzer, freqClick);
    delay(60);
    noTone(pinBuzzer);

    while (millis() - tInicio < periodoPulso) {
      delay(1);
    }
  }

inicioSilencio = millis(); // fija el inicio exacto del compas
  inicioCompas = millis();   // marca el instante 0 del compas
  grabandoCompas = true;     // activa el disparo automatico
}


void cerrarCompas4x4() {
  if (inicio == nullptr || compasCerrado) return;

  unsigned long duracionTotal = 0;
  Nodo* aux = inicio;
  while (aux != nullptr) {
    duracionTotal += aux->duracion;
    aux = aux->siguiente;
  }

  unsigned long resto = duracionTotal % duracionCompas4x4;
  unsigned long silencioRelleno = 0;

  if (resto > 0) {
    silencioRelleno = duracionCompas4x4 - resto;
    agregarNodo(0, silencioRelleno);
  }

  unsigned long duracionFinal = duracionTotal + silencioRelleno;
  compasCerrado = true;

  Serial.println("--- CIERRE DE COMPAS 4/4 ---");
  Serial.print("Duracion grabada: "); Serial.print(duracionTotal); Serial.println(" ms");
  Serial.print("Silencio ajuste:  "); Serial.print(silencioRelleno); Serial.println(" ms");
  Serial.print("Duracion loop:    "); Serial.print(duracionFinal); Serial.println(" ms");
  Serial.print("Compases 4/4:     "); Serial.println(duracionFinal / duracionCompas4x4);
}