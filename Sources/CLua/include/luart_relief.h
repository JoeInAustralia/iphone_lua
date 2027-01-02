/*
** luart_relief.h
** The shape of a surface, for the 'camera' library: from the distances that
** a depth sensor measures, or from photos that are lit from different
** directions; and height and normal maps of it, as PNG files.
*/

#ifndef luart_relief_h
#define luart_relief_h

#include <stddef.h>
#include <stdint.h>

/*
** The average of several frames of a depth sensor. Distances are in meters;
** what is not a number above zero is missing.
*/
typedef struct luart_depth_sum luart_depth_sum;

/* NULL when out of memory. */
luart_depth_sum *luart_depth_sum_new(int width, int height);
void luart_depth_sum_free(luart_depth_sum *sum);
void luart_depth_sum_add(luart_depth_sum *sum, const void *rows, size_t bytes_per_row);
/* Writes width * height averages; 0 for places that most frames miss. */
void luart_depth_sum_average(const luart_depth_sum *sum, float *out);


/* The most photos at once. */
#define LUART_RELIEF_PHOTOS 16

typedef struct luart_surface luart_surface;

/* Returns zero when the work is to be given up. */
typedef int (*luart_relief_continue)(void *token);

/*
** From distances, row by row from the top left. 'focal' is the focal length
** in pixels, and 'center_x' and 'center_y' are where the sensor looks straight
** ahead. NULL when out of memory.
*/
luart_surface *luart_surface_from_depth(const float *distances, int width, int height,
                                        double focal, double center_x, double center_y);

/* What share of the places the sensor measured, from 0 to 1. */
double luart_surface_coverage(const luart_surface *s);

typedef enum luart_relief_problem {
  LUART_RELIEF_OK,
  LUART_RELIEF_MEMORY,
  LUART_RELIEF_STOPPED,
  LUART_RELIEF_LIGHTS,  /* the directions are too much alike */
  LUART_RELIEF_BLACK    /* a photo, whose index is in '*which', shows nothing */
} luart_relief_problem;

/*
** From 'count' photos of width * height pixels, with the brightness of each
** pixel from 0 to 1 in proportion to the light. 'lights' has three numbers for
** each photo: the direction towards the light, to the right, to the top and
** towards the camera, with a length of 1. 'real_width' is the width of what
** the photos show, in meters, or 0 when it is not known. 'even' takes out that
** a photo is brighter on the side of the lamp.
*/
luart_surface *luart_surface_from_photos(const float *const *photos, const double *lights, int count,
                                         int width, int height, double real_width, int even,
                                         luart_relief_continue keep_going, void *token,
                                         luart_relief_problem *problem, int *which);

void luart_surface_free(luart_surface *s);
int luart_surface_width(const luart_surface *s);
int luart_surface_height(const luart_surface *s);
/* Whether heights are in meters; otherwise 1 is the width of the picture. */
int luart_surface_is_measured(const luart_surface *s);
/* The measured distance at a pixel, or 0. */
double luart_surface_distance(const luart_surface *s, int x, int y);

/*
** The heights, towards the camera, with gaps filled. 'flatten' gives them
** above the flat plane that fits most of the surface. 'smooth' is the radius
** of a blur in pixels. They are valid until the next call; NULL when out of
** memory.
*/
const float *luart_surface_heights(luart_surface *s, int flatten, double smooth);

/* The lowest and highest of these heights, leaving out the odd stray one. */
int luart_surface_range(const luart_surface *s, const float *heights, double *low, double *high);

/*
** PNG files, to free with free(): 16-bit gray, with 'black' and 'white' as the
** heights that get these colors; and 8-bit RGB, in which red points right and
** green up, or down when 'flip_green'. NULL when out of memory.
*/
uint8_t *luart_surface_height_map(const luart_surface *s, const float *heights,
                                  double black, double white, size_t *length);
uint8_t *luart_surface_normal_map(const luart_surface *s, const float *heights,
                                  double strength, int flip_green, size_t *length);

#endif
