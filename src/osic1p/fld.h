/*
 * fld.h -- the field's store (src/osic1p/fld.s): its arguments in zero
 * page, as the 6502 player (src/6502) and field.c pass them.
 */
#ifndef FLD_H
#define FLD_H

#include <stdint.h>

/* (the player's fx, fy, fv...: fld.s gives them these names too) */
extern int16_t fld_x, fld_y, fld_x1;
extern uint8_t fld_v, fld_old;
extern const uint8_t *fld_ent;
extern int16_t fld_ex, fld_ey;
extern uint8_t fld_erx, fld_ery, fld_emode;
#pragma zpsym ("fld_x")
#pragma zpsym ("fld_y")
#pragma zpsym ("fld_x1")
#pragma zpsym ("fld_v")
#pragma zpsym ("fld_old")
#pragma zpsym ("fld_ent")
#pragma zpsym ("fld_ex")
#pragma zpsym ("fld_ey")
#pragma zpsym ("fld_erx")
#pragma zpsym ("fld_ery")
#pragma zpsym ("fld_emode")
void fld_init(void);
void fld_clear(void);
void fld_plot(void);
uint8_t fld_get(void);
void fld_swap(void);
void fld_hspan(void);
uint8_t fld_col(void);
void fld_ellipse(void);

#endif
