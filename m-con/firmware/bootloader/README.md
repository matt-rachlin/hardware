# bootloader

Planned: a USART bootloader in the 8 KB boot section (BOOTSZ default) so that after the first ISP session, apps load over serial. Candidates to evaluate: the STK500v2 bootloader used by the Arduino Mega 2560 (speaks to avrdude as `-c wiring`), Optiboot if it supports the 2561. Requires the BOOTRST fuse and is a decision (docs/decisions.md).

generated_by: claude-fable-5-1
