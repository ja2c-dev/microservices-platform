# Evidencias Zero Trust (ZT-39 / ZT-43)

Convención (Plan de Acción ZT-39): una prueba por fichero, nombrada
`evidencia/prompt3/fase<N>/E-<nn>-<slug>.txt`, donde `<N>` es la fase del plan
(0-4) y `<nn>` el identificador de evidencia E-01..E-42 del informe.

- **`prompt3/`** — evidencias de la remediación del prompt 3 por fase.
- **`_templates/`** — plantillas por hallazgo (`E-xx`) y por compuerta (`G-*`).
  Copiar la plantilla a la fase correspondiente y rellenarla; no editarlas.

Reglas:

- La evidencia es **salida real de comando o manifiesto aplicado**, nunca una
  afirmación. Incluir: comando exacto, salida (o extracto), cluster/fecha,
  resultado esperado vs obtenido.
- Un hallazgo E-xx queda `DONE` solo cuando su fichero existe con `ESTADO:
  VERIFICADO`; `PENDIENTE-RUNTIME` es un estado explícito, no un olvido.
- Las compuertas G0-G3 tienen su propia plantilla y agregan las E-xx que las
  componen; una compuerta no se cierra con evidencia parcial.
