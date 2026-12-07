#ifndef BBL_FOREVER_COVERAGE_VM_H
#define BBL_FOREVER_COVERAGE_VM_H

#include "lobject.h"

const char *bbl_cover_source(const char *name);
const char *bbl_cover_chunkname(lua_State *state, const char *name, char *buffer, size_t size);
void bbl_cover_compiled(Proto *proto);
void bbl_cover_statement(Proto *proto, const Instruction *pc);
int bbl_cover_branch(Proto *proto, const Instruction *pc, int taken);

#endif
