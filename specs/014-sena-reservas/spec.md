# Spec 014 — Varios servicios y seña al reservar
Estado: implementada

## Contexto y objetivo
Hoy una clienta reserva un solo servicio (con adicionales de su categoría) o un combo, y el turno queda esperando a que la admin lo confirme (specs 005 y 012). El salón pierde horas por turnos a los que la clienta no viene.

Esta spec cambia el flujo de turnos en dos cosas:
- **Varios servicios por turno:** la clienta elige uno o más servicios y combos, y el turno suma sus precios y sus duraciones.
- **Seña al reservar:** para asegurar el horario, la clienta paga por Pix un porcentaje del total (30 % por defecto, configurable por la admin). La admin ve el pago en su banco y confirma el turno como hoy. Junto al pago se muestra la política de cancelación.

La admin decide para cada clienta si tiene que pagar la seña; toda clienta nueva empieza con la seña activada.

## Usuarios
- **Clienta con sesión:** reserva y edita su turno; si su seña está activada, ve el importe, el QR de Pix y la política de cancelación.
- **Admin:** configura el porcentaje y los datos de Pix del salón, activa o desactiva la seña de cada clienta, ve en la agenda la seña de cada turno y confirma o cancela como hoy.
- **Visitante sin sesión:** sin cambios (ve los servicios en la landing; para reservar inicia sesión).

## Historias de usuario
- HU-1. Como clienta, quiero reservar varios servicios en un mismo turno para hacerme todo en una visita.
- HU-2. Como clienta, quiero ver cuánto tengo que pagar de seña y pagarlo con Pix desde el mismo teléfono para asegurar mi horario.
- HU-3. Como clienta, quiero conocer la política de cancelación antes de pagar para saber qué pasa con mi seña si cancelo.
- HU-4. Como admin, quiero cambiar el porcentaje de la seña para ajustarlo cuando lo necesite.
- HU-5. Como admin, quiero quitar la seña a las clientas de confianza para que reserven sin pagar antes.
- HU-6. Como admin, quiero ver qué turnos tienen seña y de cuánto para comprobar el pago antes de confirmarlos.

## Definiciones
- **Total del turno:** la suma de los precios de todos los servicios, combos y adicionales elegidos.
- **Seña:** el importe que la clienta paga por Pix para asegurar el turno: el porcentaje de seña del total del turno, redondeado al céntimo.
- **Porcentaje de seña:** número entero de 0 a 100 que configura la admin; 30 por defecto. Con 0 no se pide seña a nadie.
- **Seña activada:** marca de cada clienta que dice si tiene que pagar la seña al reservar.
- **Datos de pago:** el importe de la seña, el QR de Pix con ese importe, su código «Pix copia e cola» y la política de cancelación.

## Requisitos funcionales

### Varios servicios
- RF-1: EL SISTEMA deja elegir en la reserva uno o más servicios y combos disponibles, tocándolos para marcarlos o desmarcarlos; cada uno se puede elegir una sola vez.
- RF-2: CUANDO se marca un servicio, EL SISTEMA muestra debajo de él los adicionales disponibles de su categoría, sin ninguno marcado; los combos no tienen adicionales.
- RF-3: CUANDO se desmarca un servicio, EL SISTEMA desmarca también sus adicionales y conserva los demás servicios y combos elegidos.
- RF-4: EL SISTEMA calcula la duración del turno como la suma de las duraciones de todos los servicios, combos y adicionales elegidos, y su precio como la suma de sus precios.
- RF-5: MIENTRAS hay servicios elegidos, EL SISTEMA muestra desactivadas las horas libres cuya cobertura no alcanza la duración total, y avisa como hoy si se toca una.
- RF-6: MIENTRAS hay una hora elegida, EL SISTEMA muestra desactivados los servicios y combos que harían que la duración total ya no cupiera en esa hora, y avisa como hoy si se toca uno.
- RF-7: SI un servicio o combo elegido deja de estar disponible, ENTONCES EL SISTEMA lo quita de la selección, con sus adicionales, avisa de cuál se quitó y conserva los demás.
- RF-8: SI la duración total deja de caber en la hora elegida, ENTONCES EL SISTEMA quita la hora y avisa, como hoy.
- RF-9: EL SISTEMA muestra en el resumen del turno cada servicio y combo con sus adicionales y su precio, la duración total y el precio total.
- RF-10: EL SISTEMA guarda en el turno una copia de cada servicio y combo reservado, con sus adicionales, tal como estaban al reservar, y sigue leyendo los turnos antiguos de un solo servicio.
- RF-11: EL SISTEMA muestra todos los servicios reservados de un turno donde hoy muestra el único servicio: el perfil, la reserva activa, la agenda de la admin, la edición y los avisos push a la admin.
- RF-12: CUANDO la admin reserva para otra persona (spec 007) o edita un turno (spec 008), EL SISTEMA le deja elegir también varios servicios y combos, con las mismas reglas.
- RF-13: EL SISTEMA comprueba en el servidor, antes de guardar, que la duración total cabe en la hora elegida y rehace lo reservado desde la lista de precios, como hoy con un servicio (spec 012).

### La seña al agendar
- RF-14: CUANDO una clienta con la seña activada toca «Agendar turno» con todo elegido y el porcentaje de seña es mayor que 0, EL SISTEMA muestra, junto al resumen del turno, el importe de la seña y que se cobra para asegurar el horario.
- RF-15: CUANDO una clienta con la seña desactivada, o con el porcentaje en 0, toca «Agendar turno», EL SISTEMA muestra la confirmación de hoy, sin seña.
- RF-16: CUANDO se confirma un turno con seña y se guarda, EL SISTEMA muestra, después de los detalles del turno, los datos de pago: el importe, el QR de Pix con ese importe, un botón para copiar el código «Pix copia e cola» y la política de cancelación.
- RF-17: CUANDO se toca el botón de copiar, EL SISTEMA copia el código «Pix copia e cola» y avisa de que se copió.
- RF-18: EL SISTEMA calcula la seña en el servidor, al guardar el turno, con el porcentaje y la marca de la clienta vigentes en ese momento, y la guarda en el turno junto con el porcentaje usado. La clienta no puede cambiar el importe.
- RF-19: MIENTRAS el turno de la clienta tiene seña y espera confirmación, EL SISTEMA le deja volver a ver los datos de pago desde su turno activo en Reservas y en el Perfil.
- RF-20: CUANDO la admin confirma el turno, EL SISTEMA deja de ofrecer a la clienta los datos de pago.
- RF-21: EL SISTEMA no pide seña en los turnos que reserva la admin para otra persona (spec 007).

### Editar un turno con seña
- RF-22: CUANDO una clienta edita un turno con seña (spec 006) y el nuevo total hace subir la seña, EL SISTEMA muestra, al guardar, los datos de pago con solo la diferencia entre la nueva seña y la que ya se pidió.
- RF-23: CUANDO una clienta edita un turno con seña y la seña no sube (baja, o solo cambia el día o la hora), EL SISTEMA no pide ningún pago.
- RF-24: EL SISTEMA calcula la seña de una edición con el porcentaje guardado en el turno, no con el porcentaje actual.
- RF-25: CUANDO una clienta edita un turno sin seña, EL SISTEMA no pide ningún pago, aunque su seña esté activada ahora.

### Configuración de la admin
- RF-26: EL SISTEMA permite a la admin cambiar el porcentaje de seña (un entero de 0 a 100) en los ajustes del calendario.
- RF-27: EL SISTEMA permite a la admin guardar los datos de Pix del salón (la clave Pix de cualquier tipo: CNPJ, teléfono, correo o aleatoria; el nombre del beneficiario y la ciudad) en los mismos ajustes.
- RF-28: SI el porcentaje es mayor que 0 y faltan los datos de Pix, ENTONCES EL SISTEMA no pide seña a nadie y se lo indica a la admin en los ajustes.
- RF-29: CUANDO la admin cambia el porcentaje, EL SISTEMA lo aplica a los turnos que se reserven desde entonces, y no cambia la seña de los ya guardados.
- RF-30: EL SISTEMA trata a toda clienta como con la seña activada mientras la admin no la desactive: a las nuevas y a las que ya existían antes de esta spec (una ficha sin la marca cuenta como activada).
- RF-31: EL SISTEMA muestra en la lista de clientas de la admin si cada una tiene la seña activada, con un interruptor para cambiarlo.
- RF-32: CUANDO la admin cambia la seña de una clienta, EL SISTEMA lo aplica a sus próximas reservas y no cambia los turnos ya guardados.
- RF-33: EL SISTEMA solo deja cambiar el porcentaje, los datos de Pix y la seña de una clienta a la admin; la clienta no puede cambiar su propia marca.

### La admin y los turnos con seña
- RF-34: MIENTRAS un turno con seña espera confirmación, EL SISTEMA muestra en su tarjeta de la agenda la marca «Seña pendiente» con su importe.
- RF-35: CUANDO un turno con seña está confirmado o cancelado, EL SISTEMA muestra en su tarjeta el importe de la seña pedida, sin la marca de pendiente.
- RF-36: EL SISTEMA no añade estados nuevos al turno: un turno con seña espera confirmación hasta que la admin, al ver el pago, lo confirma, o lo cancela si no llega.

### Política de cancelación
- RF-37: EL SISTEMA muestra la política de cancelación, en español y en portugués, con los datos de pago (RF-16) y al cancelar un turno con seña.
- RF-38: EL SISTEMA muestra la política con el texto de la autora (más abajo), donde el plazo para cancelar o cambiar el horario es el margen de edición que configura la admin, en el momento en que se muestra.
- RF-38a: EL SISTEMA escribe el margen en horas y minutos, en el idioma elegido («24 horas», «1 hora», «1 hora y 30 minutos» / «24 horas», «1 hora», «1 hora e 30 minutos»).
- RF-38b: SI el margen de edición es 0 (sin margen), ENTONCES EL SISTEMA muestra la política sin las dos frases del plazo (la segunda y la tercera).
- RF-39: EL SISTEMA publica la política de cancelación en la web, junto a las páginas legales (spec 013), con el margen de edición actual también para quien no tiene sesión, y la enlaza desde la página de privacidad.

## Requisitos no funcionales
- RNF-1: Todos los textos nuevos van en español y en portugués (RC-1); los nombres de los servicios siguen viniendo de la lista de precios en los dos idiomas.
- RNF-2: El QR, el botón de copiar, los interruptores y la marca de seña cumplen el contraste AA, funcionan con el lector de pantalla (el QR se anuncia como «QR de Pix por R$ X») y con el texto al 200 %, en tema claro y oscuro.
- RNF-3: El código «Pix copia e cola» sigue el estándar del Banco Central de Brasil (BR Code) y lo lee la app de cualquier banco brasileño.
- RNF-4: Las sumas, los redondeos y la seña se prueban con funciones puras, en la app y en el servidor, con los mismos casos.
- RNF-5: Ningún pago pasa por la app ni por el servidor: la app solo muestra el QR, y la admin comprueba el pago en su banco.

## Plataformas
- **Web y Android/iOS:** el mismo flujo. En Android/iOS el botón de copiar es la forma principal de pagar desde el mismo teléfono; en la web el QR se escanea con el teléfono.
- **Admin:** el porcentaje, los datos de Pix y la seña por clienta, en las pantallas que ya tiene en las dos plataformas.

## Navegación
- La reserva: la pestaña Reservas (Android/iOS) y `/booking` (Web), como hoy.
- Los datos de pago se abren tras agendar o editar, y desde el turno activo en Reservas y en el Perfil mientras espera confirmación.
- El porcentaje y los datos de Pix, en los ajustes del calendario de la admin.
- La seña por clienta, en la lista de clientas de la admin.
- La política de cancelación, en la web junto a las páginas legales.

## Casos límite
- La clienta cierra los datos de pago sin pagar: el turno queda esperando confirmación y puede volver a abrirlos desde su turno activo.
- La clienta no paga: la admin cancela el turno a mano (spec 010) y la hora se libera.
- La admin cambia el porcentaje mientras una clienta está en la confirmación: la seña se calcula en el servidor al guardar (RF-18), y la clienta ve el importe guardado en los datos de pago.
- La admin desactiva la seña de una clienta con un turno ya guardado con seña: el turno conserva su seña (RF-32).
- El total tiene precios «desde»: la seña se calcula sobre el precio que muestra la lista.
- La seña redondeada es 0 (por ejemplo, un servicio de R$ 0,01): no se pide pago.
- Una edición baja el total: no se pide nada ni se devuelve desde la app; la admin gestiona la diferencia según la política.
- Una clienta bloqueada cancela su turno con seña: se le muestra la política como a las demás.
- Turnos antiguos (antes de esta spec): no tienen seña ni varios servicios, y se siguen mostrando igual.
- Clientas que ya existían antes de esta spec: tienen la seña activada (RF-30); la admin la desactiva a las de confianza.
- La política y la app usan el mismo plazo, el margen de edición: hasta el margen la clienta cancela o edita en la app; después ya no puede, y la política avisa de que la seña puede retenerse. La app no devuelve ni retiene nada (RNF-5); lo decide el salón.
- La admin cambia el margen después de que una clienta pagó: la política muestra siempre el margen actual, no el que había al reservar.
- El margen guardado no es una de las opciones (por ejemplo, 90 minutos): se escribe en horas y minutos (RF-38a).

## Fuera de alcance
- Cobro automático, pasarelas de pago y confirmación automática del pago.
- Cancelación automática de los turnos sin pagar.
- Devoluciones desde la app.
- Un estado nuevo del turno.
- Que la admin edite el texto de la política desde la app (solo cambia el plazo, con el margen de edición).
- Seña en los turnos que reserva la admin.

## Criterios de finalización
- Una clienta reserva varios servicios y combos con adicionales; el turno suma precios y duraciones y se guarda en el servidor con todo lo reservado.
- Una clienta con seña activada ve el importe al agendar y, tras guardar, el QR de Pix con ese importe, el botón de copiar y la política; el código se paga desde la app de un banco brasileño.
- La admin cambia el porcentaje y los datos de Pix, y activa o desactiva la seña de una clienta; los cambios valen para las reservas siguientes.
- La agenda muestra la seña pendiente, y confirmar o cancelar funciona como hoy.
- Editar un turno con seña pide solo la diferencia cuando sube.
- La política de cancelación está en la app y en la web, en ES y PT.
- Todos los tests en verde (Flutter y `functions/`), `dart format` sin cambios y `flutter analyze` sin avisos.

## Texto de la política de cancelación
Texto de la autora (2026-12-01). El portugués es el original; el español es una traducción para que la autora la revise. `{margen}` es el margen de edición escrito como dice RF-38a; con el margen en 0 se quitan las frases que lo usan (RF-38b).

**Portugués (original):**

> Nossa política de agendamento:
>
> - O horário é confirmado após o pagamento do sinal.
> - Cancelamentos e remarcações devem ser solicitados com pelo menos {margen} de antecedência.
> - Em caso de falta, cancelamento ou remarcação com menos de {margen}, o sinal poderá ser retido, conforme as condições previamente informadas e a legislação aplicável.
> - Para solicitações feitas dentro do prazo, o valor poderá ser devolvido ou utilizado em um novo agendamento, conforme a escolha da cliente.
> - Situações excepcionais e direitos legais de cancelamento serão respeitados.
>
> Essa medida não é apenas sobre um valor financeiro. É sobre respeito, compromisso e valorização de um trabalho que começa muito antes de você se sentar à minha mesa.
>
> Assim como respeito o seu tempo, agradeço por respeitar o meu. 💚

**Español (traducción):**

> Nuestra política de reservas:
>
> - El horario se confirma después del pago de la seña.
> - Las cancelaciones y los cambios de horario deben solicitarse con al menos {margen} de antelación.
> - En caso de inasistencia, cancelación o cambio de horario con menos de {margen}, la seña podrá retenerse, según las condiciones informadas previamente y la legislación aplicable.
> - Para las solicitudes hechas dentro del plazo, el importe podrá devolverse o usarse en una nueva reserva, según lo que elija la clienta.
> - Se respetarán las situaciones excepcionales y los derechos legales de cancelación.
>
> Esta medida no es solo una cuestión de dinero. Es una cuestión de respeto, compromiso y valoración de un trabajo que empieza mucho antes de que te sientes a mi mesa.
>
> Así como respeto tu tiempo, te agradezco que respetes el mío. 💚

## Dudas abiertas
Ninguna. Resueltas el 2026-12-01: las clientas que ya existían tienen la seña activada (RF-30); los datos de Pix los pone la admin en los ajustes (RF-27); el texto de la política es el de arriba, con el margen de edición como plazo (RF-38). El margen de edición se podrá leer sin sesión para la página web de la política (RF-39; decisión de la autora, 2026-12-01).
