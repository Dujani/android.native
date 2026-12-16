/* ABI versionada de handlers: el daemon y la app comprueban esta version
 * en el manifiesto del componente antes de instalar/cargar un handler.
 * Subir solo con cambios incompatibles de la interfaz handler<->daemon. */
#ifndef CSPLOIT_HANDLER_ABI_H
#define CSPLOIT_HANDLER_ABI_H
#define CSPLOIT_HANDLER_ABI_VERSION 2
/* Simbolo exportado por cada handler para verificacion en carga. */
#define CSPLOIT_HANDLER_ABI_SYMBOL csploit_handler_abi_version
#endif
