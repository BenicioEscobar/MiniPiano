import processing.serial.*;

Serial puerto;
String estado = "Sin conexion";
String mensaje = "Toca las teclas en tu ESP32 o apreta T para calibrar 4/4...";

// 8 teclas del piano (coinciden con Minipiano.ino)
String[] nombres = {"DO", "RE", "MI", "FA", "SOL", "LA", "SI", "DO5"};
int[] notasHz    = {262, 294, 330, 349, 392, 440, 494, 523};

// Grabacion guardada en dos arreglos simples (frecuencia y duracion en ms)
int MAX_EVENTOS = 1000;
int[] grabFreq = new int[MAX_EVENTOS];
int[] grabDur  = new int[MAX_EVENTOS];
int totalEventos = 0;

int teclaActiva = -1;
int nroArchivo = 1;
int SAMPLE_RATE = 44100; // Frecuencia estandar de audio para WAV (Reaper)

// --- Datos de Minimos Cuadrados y metronomo visual 4/4 ---
String bpmTexto    = "120.00 BPM (def)";
String compasTexto = "2000 ms";
String rmseTexto   = "--";
String r2Texto     = "--";
String estado4x4   = "SIN CALIBRAR";
int pulsoActual    = 0;       // 0 = apagado, 1..4 = pulso activo
boolean grabando4x4  = false;
boolean loopeando4x4 = false;

// --- AGREGADO: temporizador local para mostrar el avance del compas 4/4 ---
int duracionCompasMs  = 2000;
int inicioGrabacionMs = 0;

void setup() {
  size(720, 560);
  textAlign(CENTER, CENTER);

  // Lista los puertos disponibles en la consola de abajo para referencia
  printArray(Serial.list());

  String puertoElegido = "COM5";
  try {
    puerto = new Serial(this, puertoElegido, 115200);
    puerto.bufferUntil('\n');
    estado = "Conectado: " + puertoElegido;
  } catch (Exception e) {
    estado = "Error al abrir " + puertoElegido + " (cerra Monitor Serie de Arduino)";
  }
}

void draw() {
  background(20, 28, 45);

  // Encabezado
  fill(255);
  textSize(22);
  text("MINI PIANO ESP32", width / 2, 30);

  fill(170);
  textSize(13);
  text(estado + "   |   Eventos grabados: " + totalEventos, width / 2, 56);

  // Dibujar las 8 teclas
  for (int i = 0; i < 8; i++) {
    int x = 25 + i * 85;
    int y = 82;
    int w = 75;
    int h = 120;

    if (i == teclaActiva) {
      fill(56, 189, 248); // Resaltado cuando suena
    } else {
      fill(35, 48, 72);
    }
    stroke(100);
    rect(x, y, w, h, 8);

    fill(255);
    textSize(18);
    text(nombres[i], x + w / 2, y + 48);
    textSize(12);
    text(notasHz[i] + " Hz", x + w / 2, y + 80);
  }

  // Panel de Minimos Cuadrados e indicador 4/4
  dibujarPanel4x4();

  // Fila 1 de botones: control del ESP32
  dibujarBoton(25,  324, 160, 44, "PLAY [P]",   color(16, 185, 129));
  dibujarBoton(195, 324, 160, 44, "LOOP [L]",   color(139, 92, 246));
  dibujarBoton(365, 324, 160, 44, "STOP [S]",   color(245, 158, 11));
  dibujarBoton(535, 324, 160, 44, "BORRAR [B]", color(239, 68, 68));

  // Fila 2 de botones: calibracion y grabacion 4/4
  dibujarBoton(25,  380, 330, 44, "TAP TEMPO 4/4 [T]", color(236, 72, 153));
  dibujarBoton(365, 380, 330, 44, "GRABAR 4/4 [C]",    color(99, 102, 241));

  // Fila 3 de botones: guardar archivos en la PC
  dibujarBoton(25,  436, 330, 44, "GUARDAR AUDIO WAV [W]", color(14, 165, 233));
  dibujarBoton(365, 436, 330, 44, "GUARDAR TEXTO CSV [G]", color(20, 184, 166));

  // Mensaje inferior
  fill(220);
  textSize(13);
  text(mensaje, width / 2, 520);
}

// Dibuja metricas numericas y las 4 luces de compas
void dibujarPanel4x4() {
  fill(30, 41, 65);
  stroke(71, 85, 105);
  rect(25, 216, 670, 92, 10);

  // Columna izquierda: resultados de Minimos Cuadrados
  textAlign(LEFT, CENTER);
  noStroke();
  fill(148, 163, 184);
  textSize(11);
  text("CALCULO NUMERICO - MINIMOS CUADRADOS (COMPAS 4/4)", 42, 236);

  fill(248, 250, 252);
  textSize(14);
  text("Tempo: " + bpmTexto + "   |   Compas: " + compasTexto, 42, 263);

  fill(186, 230, 253);
  textSize(13);
  text("RMSE: " + rmseTexto + "   |   R^2: " + r2Texto, 42, 288);

  // Columna derecha: indicador visual de los 4 tiempos
  textAlign(CENTER, CENTER);
  if (grabando4x4) {
    fill(52, 211, 153);
  } else if (loopeando4x4) {
    fill(196, 181, 253);
  } else {
    fill(203, 213, 225);
  }
  textSize(11);
  text(estado4x4, 560, 236);

  // Calcula en que tiempo (1..4) va la grabacion en vivo
  int pulsoGrabacion = 0;
  if (grabando4x4 && duracionCompasMs > 0) {
    int transcurrido = millis() - inicioGrabacionMs;
    int durPulso = max(1, duracionCompasMs / 4);
    pulsoGrabacion = constrain((transcurrido / durPulso) + 1, 1, 4);
  }

  for (int b = 1; b <= 4; b++) {
    int cx = 445 + (b - 1) * 58 + 28;
    int cy = 274;

    if (grabando4x4) {
      // Se van prendiendo en verde los tiempos 1..4 mientras corre el compas
      if (b <= pulsoGrabacion) {
        fill(16, 185, 129);
        stroke(110, 231, 183);
      } else {
        fill(20, 45, 42);
        stroke(52, 211, 153);
      }
    } else if (loopeando4x4) {
      // Violeta cuando el loop automatico ya esta sonando
      fill(139, 92, 246);
      stroke(196, 181, 253);
    } else if (pulsoActual == b) {
      // Pulso 1 en amarillo/dorado (acento) y 2..4 en celeste
      fill(b == 1 ? color(245, 158, 11) : color(56, 189, 248));
      stroke(255);
    } else {
      fill(20, 28, 45);
      stroke(71, 85, 105);
    }

    ellipse(cx, cy, 36, 36);
    fill(255);
    textSize(14);
    text(str(b), cx, cy);
  }
}

void dibujarBoton(int x, int y, int w, int h, String texto, color c) {
  fill(c);
  noStroke();
  rect(x, y, w, h, 8);
  fill(255);
  textSize(14);
  text(texto, x + w / 2, y + h / 2);
}

// Click con el mouse en los botones
void mousePressed() {
  if (mouseY >= 324 && mouseY <= 368) {
    if (mouseX >= 25  && mouseX <= 185) enviarComando('p');
    if (mouseX >= 195 && mouseX <= 355) enviarComando('l');
    if (mouseX >= 365 && mouseX <= 525) enviarComando('s');
    if (mouseX >= 535 && mouseX <= 695) enviarComando('b');
  }
  if (mouseY >= 380 && mouseY <= 424) {
    if (mouseX >= 25  && mouseX <= 355) enviarComando('t');
    if (mouseX >= 365 && mouseX <= 695) enviarComando('c');
  }
  if (mouseY >= 436 && mouseY <= 480) {
    if (mouseX >= 25  && mouseX <= 355) guardarWAV();
    if (mouseX >= 365 && mouseX <= 695) guardarCSV();
  }
}

// Atajos de teclado
void keyPressed() {
  char k = Character.toLowerCase(key);
  if (k == 'p' || k == 'l' || k == 's' || k == 'b' || k == 't' || k == 'c') {
    enviarComando(k);
  } else if (k == 'w') {
    guardarWAV();
  } else if (k == 'g') {
    guardarCSV();
  }
}

void enviarComando(char cmd) {
  if (puerto != null) {
    puerto.write(cmd);
  }
  if (cmd == 'p') {
    grabando4x4 = false;
    loopeando4x4 = false;
    mensaje = "Reproduciendo en el ESP32...";
  }
  if (cmd == 'l') {
    grabando4x4 = false;
    loopeando4x4 = true;
    pulsoActual = 0;
    estado4x4 = "LOOPEANDO 4/4";
    mensaje = "Loopeando en el ESP32 (apreta S para frenar)";
  }
  if (cmd == 's') {
    grabando4x4 = false;
    loopeando4x4 = false;
    pulsoActual = 0;
    estado4x4 = "DETENIDO";
    mensaje = "Loop detenido";
  }
  if (cmd == 'b') {
    totalEventos = 0;
    teclaActiva = -1;
    grabando4x4 = false;
    loopeando4x4 = false;
    pulsoActual = 0;
    mensaje = "Grabacion borrada";
  }
  if (cmd == 't') {
    totalEventos = 0;
    teclaActiva = -1;
    grabando4x4 = false;
    loopeando4x4 = false;
    pulsoActual = 0;
    estado4x4 = "ESPERANDO 4 TAPS...";
    mensaje = "Golpea 4 veces la tecla DO (pin 27) al ritmo deseado...";
  }
  if (cmd == 'c') {
    totalEventos = 0;
    teclaActiva = -1;
    grabando4x4 = false;
    loopeando4x4 = false;
    pulsoActual = 0;
    estado4x4 = "CUENTA REGRESIVA";
    mensaje = "Preparate... escuchando cuenta regresiva 4/4";
  }
}

// Recibe cada nota, silencio y resultado numerico que envia el ESP32
void serialEvent(Serial p) {
  String linea = p.readStringUntil('\n');
  if (linea == null) return;
  linea = trim(linea);
  if (linea.length() == 0) return;

  if (linea.equals("Melodia borrada.")) {
    totalEventos = 0;
    teclaActiva = -1;
    grabando4x4 = false;
    loopeando4x4 = false;
    mensaje = "Grabacion borrada";
    return;
  }

  // Lectura de pulsos de calibracion y cuenta regresiva
  if (linea.startsWith("Pulso ") && linea.length() >= 7) {
    char dig = linea.charAt(6);
    if (dig >= '1' && dig <= '4') {
      pulsoActual = dig - '0';
      grabando4x4 = false;
      loopeando4x4 = false;
      if (linea.indexOf("en t =") != -1) {
        estado4x4 = "TAP " + pulsoActual + "/4";
        mensaje = linea;
      } else {
        estado4x4 = "CUENTA " + pulsoActual + "/4";
        mensaje = "Cuenta regresiva: pulso " + pulsoActual + " de 4";
      }
    }
    return;
  }

  if (linea.indexOf("EMPEZA A TOCAR!") != -1) {
    pulsoActual = 0;
    grabando4x4 = true;
    loopeando4x4 = false;
    inicioGrabacionMs = millis();
    estado4x4 = "GRABANDO 4/4...";
    mensaje = "EMPEZA A TOCAR! El loop arranca solo al cerrar el compas 4/4";
    return;
  }

  if (linea.startsWith("No se toco ninguna nota")) {
    pulsoActual = 0;
    grabando4x4 = false;
    loopeando4x4 = false;
    estado4x4 = "SIN NOTAS";
    mensaje = linea;
    return;
  }

  if (linea.startsWith("Tempo fuera de rango")) {
    pulsoActual = 0;
    grabando4x4 = false;
    loopeando4x4 = false;
    estado4x4 = "FUERA DE RANGO";
    mensaje = linea;
    return;
  }

  if (linea.startsWith("Tempo estimado:")) {
    bpmTexto = trim(linea.substring(linea.indexOf(':') + 1));
    return;
  }

  if (linea.startsWith("Compas 4/4")) {
    compasTexto = trim(linea.substring(linea.indexOf(':') + 1));
    try {
      String numTxt = trim(compasTexto.replace("ms", ""));
      duracionCompasMs = max(200, Integer.parseInt(numTxt));
    } catch (Exception e) {
    }
    return;
  }

  if (linea.startsWith("Error RMSE:")) {
    rmseTexto = trim(linea.substring(linea.indexOf(':') + 1));
    return;
  }

  if (linea.startsWith("Coeficiente R^2:")) {
    r2Texto = trim(linea.substring(linea.indexOf(':') + 1));
    return;
  }

  // Detecta el disparo automatico del loop al cerrar el compas 4/4
  if (linea.indexOf("CIERRE DE COMPAS 4/4") != -1) {
    grabando4x4 = false;
    loopeando4x4 = true;
    pulsoActual = 0;
    estado4x4 = "LOOPEANDO 4/4";
    return;
  }

  // Agrega al WAV/CSV el silencio final que calculo el ESP32 para cerrar 4/4
  if (linea.startsWith("Silencio ajuste:")) {
    grabando4x4 = false;
    loopeando4x4 = true;
    pulsoActual = 0;
    estado4x4 = "LOOPEANDO 4/4";
    try {
      String numTxt = trim(linea.substring(linea.indexOf(':') + 1).replace("ms", ""));
      int silAjuste = Integer.parseInt(numTxt);
      if (silAjuste > 0 && totalEventos < MAX_EVENTOS) {
        grabFreq[totalEventos] = 0;
        grabDur[totalEventos] = silAjuste;
        totalEventos++;
      }
      mensaje = "Loop 4/4 activo (+ " + silAjuste + " ms de ajuste) - Apreta S para frenar";
    } catch (Exception e) {
    }
    return;
  }

  // --- Lectura original de notas y silencios (indice,duracion) ---
  String[] partes = split(linea, ',');
  if (partes.length != 2) return;
  if (totalEventos >= MAX_EVENTOS) return;

  try {
    int dur = Integer.parseInt(trim(partes[1]));
    if (dur <= 0) return;

    if (partes[0].equals("Silencio")) {
      grabFreq[totalEventos] = 0;
      grabDur[totalEventos] = dur;
      totalEventos++;
      teclaActiva = -1;
      mensaje = "Silencio (" + dur + " ms)";
    } else {
      int idx = Integer.parseInt(trim(partes[0]));
      if (idx >= 0 && idx < 8) {
        grabFreq[totalEventos] = notasHz[idx];
        grabDur[totalEventos] = dur;
        totalEventos++;
        teclaActiva = idx;
        mensaje = "Nota: " + nombres[idx] + " (" + notasHz[idx] + " Hz) - " + dur + " ms";
      }
    }
  } catch (Exception e) {
    // Ignora mensajes de arranque del ESP32
  }
}

// ====================================================================
// ARCHIVO 1: GUARDAR EN FORMATO TEXTO (.csv)
// ====================================================================
void guardarCSV() {
  if (totalEventos == 0) {
    mensaje = "No hay notas grabadas para guardar";
    return;
  }

  String[] lineas = new String[totalEventos + 1];
  lineas[0] = "tipo,frecuencia_hz,duracion_ms";

  for (int i = 0; i < totalEventos; i++) {
    if (grabFreq[i] == 0) {
      lineas[i + 1] = "SILENCIO,0," + grabDur[i];
    } else {
      lineas[i + 1] = "NOTA," + grabFreq[i] + "," + grabDur[i];
    }
  }

  String ruta = "grabaciones/melodia_" + nroArchivo + ".csv";
  saveStrings(ruta, lineas);
  nroArchivo++;
  mensaje = "CSV guardado en: " + ruta;
  println("Archivo guardado en: " + sketchPath(ruta));
}

// ====================================================================
// ARCHIVO 2: GUARDAR EN FORMATO AUDIO BINARIO (.wav para Reaper)
// ====================================================================
int calcularMuestras(int duracionMs) {
  return max(1, round((duracionMs / 1000.0) * SAMPLE_RATE));
}

void guardarWAV() {
  if (totalEventos == 0) {
    mensaje = "No hay notas grabadas para exportar";
    return;
  }

  // 1. Contar cuantas muestras de audio tiene toda la melodia
  int totalMuestras = 0;
  for (int i = 0; i < totalEventos; i++) {
    totalMuestras += calcularMuestras(grabDur[i]);
  }

  // Cada muestra de 16 bits ocupa 2 bytes (Mono, 44100 Hz)
  int dataSize = totalMuestras * 2;
  byte[] wav = new byte[44 + dataSize];
  int pos = 0;

  // 2. Cabecera estandar WAV (44 bytes en formato Little-Endian)
  escribirTexto(wav, pos, "RIFF");         pos += 4;
  escribirInt(wav, pos, 36 + dataSize);    pos += 4;
  escribirTexto(wav, pos, "WAVE");         pos += 4;
  escribirTexto(wav, pos, "fmt ");         pos += 4;
  escribirInt(wav, pos, 16);               pos += 4; // Tamano subcabecera PCM
  escribirShort(wav, pos, 1);              pos += 2; // Formato 1 = PCM
  escribirShort(wav, pos, 1);              pos += 2; // Canales = 1 (Mono)
  escribirInt(wav, pos, SAMPLE_RATE);      pos += 4; // 44100 Hz
  escribirInt(wav, pos, SAMPLE_RATE * 2);  pos += 4; // Bytes por segundo
  escribirShort(wav, pos, 2);              pos += 2; // Bytes por muestra
  escribirShort(wav, pos, 16);             pos += 2; // 16 bits por muestra
  escribirTexto(wav, pos, "data");         pos += 4;
  escribirInt(wav, pos, dataSize);         pos += 4;

  // 3. Generar la onda senoidal de cada nota: y(t) = A * sin(2 * PI * f * t)
  float amplitud = 24000.0;
  int fadeMax = round(SAMPLE_RATE * 0.005); // 5 ms suave para evitar clicks

  for (int i = 0; i < totalEventos; i++) {
    int nMuestras = calcularMuestras(grabDur[i]);
    int fade = min(fadeMax, nMuestras / 4);

    if (grabFreq[i] == 0) {
      // Silencio: deja los bytes en 0 y avanza
      pos += nMuestras * 2;
    } else {
      float fase = 0;
      float paso = TWO_PI * grabFreq[i] / float(SAMPLE_RATE);

      for (int s = 0; s < nMuestras; s++) {
        // Suavizado al inicio y final de la nota
        float env = 1.0;
        if (fade > 0) {
          if (s < fade) env = float(s) / float(fade);
          else if (s > nMuestras - fade) env = float(nMuestras - s) / float(fade);
        }

        int muestra = round(sin(fase) * env * amplitud);
        muestra = constrain(muestra, -32768, 32767);
        escribirShort(wav, pos, muestra);
        pos += 2;

        fase += paso;
        if (fase >= TWO_PI) fase -= TWO_PI;
      }
    }
  }

  String ruta = "grabaciones/melodia_" + nroArchivo + ".wav";
  saveBytes(ruta, wav);
  nroArchivo++;
  mensaje = "WAV guardado en: " + ruta;
  println("Archivo guardado en: " + sketchPath(ruta));
}

// Funciones auxiliares para escribir bytes en el archivo binario WAV
void escribirTexto(byte[] buf, int pos, String txt) {
  for (int i = 0; i < txt.length(); i++) {
    buf[pos + i] = byte(txt.charAt(i));
  }
}

void escribirInt(byte[] buf, int pos, int v) {
  buf[pos]     = byte(v & 0xFF);
  buf[pos + 1] = byte((v >> 8) & 0xFF);
  buf[pos + 2] = byte((v >> 16) & 0xFF);
  buf[pos + 3] = byte((v >> 24) & 0xFF);
}

void escribirShort(byte[] buf, int pos, int v) {
  buf[pos]     = byte(v & 0xFF);
  buf[pos + 1] = byte((v >> 8) & 0xFF);
}
