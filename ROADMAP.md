# Roadmap — Mi Jardín

Única fuente de verdad de qué está hecho, qué está en curso y qué viene después.
Contrastado con el código el 2026-12-29.

Las features con decisiones de producto tienen su spec en `specs/`. El flujo de trabajo está en `CLAUDE.md`.

## En curso

### Validar PlantNet como cuarto votante
Desplegado el 2026-08-21, invisible para el usuario. PlantNet corrige el nombre científico cuando está muy seguro y algún modelo de IA coincide con él.

- **Falta:** pasar el checklist con datos reales (cobertura, divergencias, latencia) y dar el visto bueno.
- **Checklist:** [VERIFICATION.md](.planning/phases/05-plantnet-fourth-provider/VERIFICATION.md)
- **Desbloquea:** decidir el futuro del motor de identificación (ver Ideas).

## Pendiente

Sin orden de prioridad decidido.

| Qué | Detalle | Spec |
|---|---|---|
| **Onboarding de primer uso** | Hay que reconciliar dos ideas: los requisitos piden 3 pantallas de intro que se puedan saltar, y la [decisión del 2026-05-01](.planning/notes/re-encuadre-dual-mode-decision.md) las descartó a favor de ayudas contextuales. | Por escribir |
| **Precisión de los prompts** | El riego estructurado ya funciona, pero la precisión no mejoró: 83,9 % frente a 87,1 % antes, dentro del margen de error con 31 fotos. Se aceptó en su día. Antes de tocar el prompt otra vez, ampliar el set de prueba a 60-100 fotos. | Por escribir |
| **Apodos para las plantas** | Poner nombre propio a cada planta de casa. | Por escribir |
| **Nombre antiguo en títulos de pestaña** | Regar, Mapa y las dos pantallas de contraseña aún dicen "Mi Plantita Feliz" en vez de "Mi Jardín". | No necesita |

## Ideas (sin comprometer)

| Idea | Cuándo retomarla |
|---|---|
| **Motor de identificación v2:** dar más peso a PlantNet, o dejar PlantNet + 1 modelo de IA | Con los datos de la validación de PlantNet |
| **Cuaderno de campo:** ficha botánica para plantas silvestres (hábitat, floración, toxicidad) | Si los usuarios piden más información de sus descubrimientos. Riesgo: la IA puede inventar la toxicidad, exige revisión humana |
| **Clasificación automática casa / silvestre** ([detalle](.planning/seeds/smart-classification-inference.md)) | Con 100 o más plantas clasificadas a mano |
| **Historial de riegos por planta** | Sin fecha |
| **Ajuste estacional del riego** | Sin fecha |
| **Marcar riego sin conexión** | Sin fecha |
| **Recordatorios de riego (notificaciones)** | Cuando la lista de riego demuestre que crea hábito |
| **App nativa para iOS** | Sin fecha; hoy iOS va por PWA |

## Hecho

| Qué | Cuándo |
|---|---|
| Migración desde Lovable, login, historial en Supabase, PWA y PostHog | Antes de mayo de 2026 |
| Respuesta más rápida al identificar | 2026-04-28 |
| Clasificar plantas: mi jardín / descubrimiento | 2026-05-15 |
| Mapa de descubrimientos | 2026-05-17 |
| Frecuencia de riego estructurada en la identificación | 2026-05-17 |
| Detalle sin cuidados para plantas silvestres | 2026-05-20 |
| Calendario de riego: frecuencia editable, marcar riego y último riego | 2026-05-28 |
| Carga más rápida de Mis plantas, Regar y Mapa | 2026-08-12 |
| App Android en Google Play (producción desde la v1.3.0) | 2026-08-15 |
| Icono y nombre "Mi Jardín" unificados | 2026-10-22 |

## Fuera de alcance

Funciones sociales, gamificación, integración con el clima y login con Google o Apple.

---

El historial detallado hasta agosto de 2026 está en `.planning/`. Es un archivo: no se actualiza.
