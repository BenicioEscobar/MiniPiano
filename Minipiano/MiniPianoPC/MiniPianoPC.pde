import processing.serial.*;

Serial puerto;
String estado = "Sin conexion";
String mensaje = "Toca las teclas en tu ESP32 para grabar...";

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

void setup() {
  size(720, 430);
  textAlign(CENTER, CENTER);

  // Lista los puertos disponibles en la consola de abajo
  String[] puertos = Serial.list();
  printArray(puertos);

  if (puertos.length > 0) {
    // Si tu ESP32 no es puertos[0], cambialo por ejemplo a "COM3"
    String puertoElegido = puertos[0];
    try {
      puerto = new Serial(this, puertoElegido, 115200);
      puerto.bufferUntil('\n');
      estado = "Conectado: " + puertoElegido;
    } catch (Exception e) {
      estado = "Puerto ocupado (cerra Monitor Serie de Arduino)";
    }
  }
}

void draw() {
  background(20, 28, 45);

  // Encabezado
  fill(255);
  textSize(22);
  text("MINI PIANO ESP32", width / 2, 32);

  fill(170);
  textSize(13);
  text(estado + "   |   Eventos grabados: " + totalEventos, width / 2, 60);

  // Dibujar las 8 teclas
  for (int i = 0; i < 8; i++) {
    int x = 25 + i * 85;
    int y = 90;
    int w = 75;
    int h = 130;

    if (i == teclaActiva) {
      fill(56, 189, 248); // Resaltado cuando suena
    } else {
      fill(35, 48, 72);
    }
    stroke(100);
    rect(x, y, w, h, 8);

    fill(255);
    textSize(18);
    text(nombres[i], x + w / 2, y + 52);
    textSize(12);
    text(notasHz[i] + " Hz", x + w / 2, y + 85);
  }

  // Fila 1 de botones: control del ESP32
  dibujarBoton(25,  245, 160, 45, "PLAY [P]",   color(16, 185, 129));
  dibujarBoton(195, 245, 160, 45, "LOOP [L]",   color(139, 92, 246));
  dibujarBoton(365, 245, 160, 45, "STOP [S]",   color(245, 158, 11));
  dibujarBoton(535, 245, 160, 45, "BORRAR [B]", color(239, 68, 68));

  // Fila 2 de botones: guardar archivos en la PC
  dibujarBoton(25,  305, 330, 45, "GUARDAR AUDIO WAV [W]", color(14, 165, 233));
  dibujarBoton(365, 305, 330, 45, "GUARDAR TEXTO CSV [G]", color(20, 184, 166));

  // Mensaje inferior
  fill(220);
  textSize(13);
  text(mensaje, width / 2, 390);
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
  if (mouseY >= 245 && mouseY <= 290) {
    if (mouseX >= 25  && mouseX <= 185) enviarComando('p');
    if (mouseX >= 195 && mouseX <= 355) enviarComando('l');
    if (mouseX >= 365 && mouseX <= 525) enviarComando('s');
    if (mouseX >= 535 && mouseX <= 695) enviarComando('b');
  }
  if (mouseY >= 305 && mouseY <= 350) {
    if (mouseX >= 25  && mouseX <= 355) guardarWAV();
    if (mouseX >= 365 && mouseX <= 695) guardarCSV();
  }
}

// Atajos de teclado
void keyPressed() {
  char k = Character.toLowerCase(key);
  if (k == 'p' || k == 'l' || k == 's' || k == 'b') {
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
  if (cmd == 'p') mensaje = "Reproduciendo en el ESP32...";
  if (cmd == 'l') mensaje = "Loopeando en el ESP32 (apreta S para frenar)";
  if (cmd == 's') mensaje = "Loop detenido";
  if (cmd == 'b') {
    totalEventos = 0;
    teclaActiva = -1;
    mensaje = "Grabacion borrada";
  }
}

// Recibe cada nota o silencio que envia el ESP32 por puerto Serie
void serialEvent(Serial p) {
  String linea = p.readStringUntil('\n');
  if (linea == null) return;
  linea = trim(linea);
  if (linea.length() == 0) return;

  if (linea.equals("Melodia borrada.")) {
    totalEventos = 0;
    teclaActiva = -1;
    mensaje = "Grabacion borrada";
    return;
  }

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
