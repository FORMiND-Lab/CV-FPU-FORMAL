// This file is used in conjuction with original source code and
// Hector.h (with GDB_COMPILE on) to produce a GDB executable. 
// Ideally the user should not have to modify this file.  
// The file CexFiles.h should provide location of counterexample files by  
// defining macros used in this file. 


#include "CexFiles.h"

#define beginCapture  dummy(); \
Hector::registerState("extF80_roundingPrecision", (void*) &extF80_roundingPrecision, 8 * sizeof(extF80_roundingPrecision)); \
Hector::registerState("softfloat_countLeadingZeros8", (void*) &softfloat_countLeadingZeros8, 8 * sizeof(softfloat_countLeadingZeros8)); \
Hector::registerState("softfloat_detectTininess", (void*) &softfloat_detectTininess, 8 * sizeof(softfloat_detectTininess)); \
Hector::registerState("softfloat_roundingMode", (void*) &softfloat_roundingMode, 8 * sizeof(softfloat_roundingMode)); \
Hector::registerState("softfloat_exceptionFlags", (void*) &softfloat_exceptionFlags, 8 * sizeof(softfloat_exceptionFlags)); \
Hector::registerState("stderr", (void*) &stderr, 8 * sizeof(stderr)); \
Hector::registerState("rounding_mode", (void*) &rounding_mode, 8 * sizeof(rounding_mode)); \
Hector::registerState("exceptions", (void*) &exceptions, 8 * sizeof(exceptions)); \
Hector::registerState("multiplier", (void*) &multiplier, 8 * sizeof(multiplier)); \
Hector::registerState("multiplicand", (void*) &multiplicand, 8 * sizeof(multiplicand)); \
Hector::registerState("addend", (void*) &addend, 8 * sizeof(addend)); \
Hector::registerState("result", (void*) &result, 8 * sizeof(result)); \
Hector::registerState("f_multiplicand.v", (void*) &f_multiplicand.v, 8 * sizeof(f_multiplicand.v)); \
Hector::registerState("f_addend.v", (void*) &f_addend.v, 8 * sizeof(f_addend.v)); \
Hector::registerState("f_result.v", (void*) &f_result.v, 8 * sizeof(f_result.v)); \
Hector::registerState("_atmp_0", (void*) &_atmp_0, 8 * sizeof(_atmp_0)); \
Hector::registerState("_atmp_1", (void*) &_atmp_1, 8 * sizeof(_atmp_1)); \
Hector::registerState("_atmp_2", (void*) &_atmp_2, 8 * sizeof(_atmp_2)); \
Hector::registerState("_atmp_3", (void*) &_atmp_3, 8 * sizeof(_atmp_3)); \
Hector::assignValues(GDB_CEX_FILE); \
Hector::dummy

#define endCapture   dummy(); \
Hector::checkValues(GDB_CEX_FILE_TO_CHECK); \
Hector::dummy

