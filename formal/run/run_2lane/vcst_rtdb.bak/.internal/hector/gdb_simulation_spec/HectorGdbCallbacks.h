// This file is used in conjuction with original source code and
// Hector.h (with GDB_COMPILE on) to produce a GDB executable. 
// Ideally the user should not have to modify this file.  
// The file CexFiles.h should provide location of counterexample files by  
// defining macros used in this file. 


#include "CexFiles.h"

#define beginCapture  dummy(); \
Hector::registerState("softfloat_detectTininess", (void*) &softfloat_detectTininess, 8 * sizeof(softfloat_detectTininess)); \
Hector::registerState("softfloat_exceptionFlags", (void*) &softfloat_exceptionFlags, 8 * sizeof(softfloat_exceptionFlags)); \
Hector::registerState("extF80_roundingPrecision", (void*) &extF80_roundingPrecision, 8 * sizeof(extF80_roundingPrecision)); \
Hector::registerState("softfloat_roundingMode", (void*) &softfloat_roundingMode, 8 * sizeof(softfloat_roundingMode)); \
Hector::registerState("softfloat_countLeadingZeros8", (void*) &softfloat_countLeadingZeros8, 8 * sizeof(softfloat_countLeadingZeros8)); \
Hector::registerState("stderr", (void*) &stderr, 8 * sizeof(stderr)); \
Hector::registerState("rounding_mode", (void*) &rounding_mode, 8 * sizeof(rounding_mode)); \
Hector::registerState("exceptions", (void*) &exceptions, 8 * sizeof(exceptions)); \
Hector::registerState("a0", (void*) &a0, 8 * sizeof(a0)); \
Hector::registerState("b0", (void*) &b0, 8 * sizeof(b0)); \
Hector::registerState("a1", (void*) &a1, 8 * sizeof(a1)); \
Hector::registerState("b1", (void*) &b1, 8 * sizeof(b1)); \
Hector::registerState("a2", (void*) &a2, 8 * sizeof(a2)); \
Hector::registerState("b2", (void*) &b2, 8 * sizeof(b2)); \
Hector::registerState("a3", (void*) &a3, 8 * sizeof(a3)); \
Hector::registerState("b3", (void*) &b3, 8 * sizeof(b3)); \
Hector::registerState("result", (void*) &result, 8 * sizeof(result)); \
Hector::registerState("_atmp_0", (void*) &_atmp_0, 8 * sizeof(_atmp_0)); \
Hector::registerState("_atmp_1", (void*) &_atmp_1, 8 * sizeof(_atmp_1)); \
Hector::registerState("_atmp_2", (void*) &_atmp_2, 8 * sizeof(_atmp_2)); \
Hector::registerState("_atmp_3", (void*) &_atmp_3, 8 * sizeof(_atmp_3)); \
Hector::registerState("_atmp_4", (void*) &_atmp_4, 8 * sizeof(_atmp_4)); \
Hector::registerState("_atmp_5", (void*) &_atmp_5, 8 * sizeof(_atmp_5)); \
Hector::registerState("_atmp_6", (void*) &_atmp_6, 8 * sizeof(_atmp_6)); \
Hector::registerState("_atmp_7", (void*) &_atmp_7, 8 * sizeof(_atmp_7)); \
Hector::registerState("_atmp_8", (void*) &_atmp_8, 8 * sizeof(_atmp_8)); \
Hector::registerState("_atmp_9", (void*) &_atmp_9, 8 * sizeof(_atmp_9)); \
Hector::registerState("_atmp_10", (void*) &_atmp_10, 8 * sizeof(_atmp_10)); \
Hector::registerState("_atmp_11", (void*) &_atmp_11, 8 * sizeof(_atmp_11)); \
Hector::registerState("_atmp_12", (void*) &_atmp_12, 8 * sizeof(_atmp_12)); \
Hector::assignValues(GDB_CEX_FILE); \
Hector::dummy

#define endCapture   dummy(); \
Hector::checkValues(GDB_CEX_FILE_TO_CHECK); \
Hector::dummy

