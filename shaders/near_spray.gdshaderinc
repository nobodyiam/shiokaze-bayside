// Each tile contains the integrated radiance and extinction up to one eye
// depth. Concentrate more of the 25 samples near the driver.
const int SPRAY_TILES = 5;
const float SPRAY_DEPTH = 15.0;
const float SPRAY_EXPONENT = 0.72;
const float SPRAY_ENCODING = 1.0;
const uint SPRAY_LAYER = 131072u;

float spray_slice(float index) {
	return SPRAY_DEPTH*pow((index+1.0)/float(SPRAY_TILES*SPRAY_TILES),1.0/SPRAY_EXPONENT);
}
