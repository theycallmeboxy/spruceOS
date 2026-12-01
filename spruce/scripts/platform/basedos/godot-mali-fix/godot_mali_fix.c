/*
 * godot_mali_fix: the EGL library PortMaster's Crusty layer loads (CRUSTY_LIBEGL) for the GKD 350H Ultra's
 * Weston-pack ports. It keeps Godot 4's 2D drawing whole on this device's Mali driver.
 *
 * The 350H Ultra's GL driver is stock's libmali (Mali-G52, g24p0, rk_so_ver 10: the newest Rockchip has
 * published for this GPU). Godot 4's 2D renderer draws each batch of items with an instanced draw call; in
 * each framebuffer pass the driver keeps only the first of them, and the rest of the pass never reaches the
 * picture: menus, backgrounds and pickups go missing, and GL reports no error. Found with Cash Cow DX
 * (Godot 4.3) on 2026-11-30. What was ruled out on the unit: the instance data and its offsets (Godot's are
 * right, item by item), unsynchronised buffer maps, uploads through glBufferSubData, glFlush after each
 * draw. What keeps every draw: glFinish after each instanced draw, so this library adds that, in Godot only.
 * Cost there: 60 fps kept, the game's CPU from about 2% to 5%.
 *
 * How: Crusty dlopens CRUSTY_LIBEGL and takes its EGL functions from it with dlsym. This library defines
 * one, eglGetProcAddress; the others resolve through its dependency, stock's /usr/lib/libEGL.so.1 (which
 * pulls in Rockchip's libmali-hook and libmali), named by path because inside the Weston session
 * libEGL.so.1 on the library path is Crusty itself. Its eglGetProcAddress is stock's (libmali-hook's),
 * except that in a program named godot* the glDrawElementsInstanced and glDrawArraysInstanced it hands out
 * call glFinish after the draw; every other program gets stock's functions as they are.
 *
 * Build (BasedOS's Buildroot toolchain; the stub only gives the library its dependency on stock's libEGL):
 *   CC=aarch64-buildroot-linux-gnu-gcc
 *   $CC -shared -fPIC -Wl,-soname,/usr/lib/libEGL.so.1 -o libegl_stub.so -x c /dev/null
 *   $CC -O2 -Wall -shared -fPIC -Wl,-soname,libgodot_mali_fix.so -o libgodot_mali_fix.so \
 *       godot_mali_fix.c -Wl,--no-as-needed ./libegl_stub.so -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>

#define STOCK_EGL "/usr/lib/libEGL.so.1"

typedef void (*proc_fn)(void);
typedef proc_fn (*gpa_fn)(const char *);
typedef void (*finish_fn)(void);
typedef void (*draw_elements_instanced_fn)(unsigned, int, unsigned, const void *, int);
typedef void (*draw_arrays_instanced_fn)(unsigned, int, int, int);

static gpa_fn stock_gpa;
static finish_fn stock_finish;
static draw_elements_instanced_fn stock_draw_elements_instanced;
static draw_arrays_instanced_fn stock_draw_arrays_instanced;

static void draw_elements_instanced(unsigned mode, int count, unsigned type, const void *indices, int instances) {
	stock_draw_elements_instanced(mode, count, type, indices, instances);
	stock_finish();
}

static void draw_arrays_instanced(unsigned mode, int first, int count, int instances) {
	stock_draw_arrays_instanced(mode, first, count, instances);
	stock_finish();
}

static int is_godot(void) {
	return strncmp(program_invocation_short_name, "godot", 5) == 0;
}

/* Stock's eglGetProcAddress: Rockchip's libmali-hook (what stock's libEGL resolves to; it keeps the hook's
 * EGL platform fixes), else libmali's own. Not through stock's libEGL.so.1 itself: it defines no functions,
 * and a lookup on it lands on Crusty's eglGetProcAddress, which calls this one: a loop. Whatever is found
 * must live in a Rockchip Mali library, for the same reason. */
static gpa_fn find_stock_gpa(void) {
	static const char *const libs[] = { "libmali-hook.so.1", "libmali.so.1" };
	for (unsigned i = 0; i < sizeof libs / sizeof *libs; i++) {
		void *h = dlopen(libs[i], RTLD_LAZY | RTLD_NOLOAD);
		void *p = h ? dlsym(h, "eglGetProcAddress") : NULL;
		Dl_info info;
		if (p && dladdr(p, &info) && info.dli_fname && strstr(info.dli_fname, "libmali")) return (gpa_fn)p;
	}
	return NULL;
}

proc_fn eglGetProcAddress(const char *name) {
	if (!stock_gpa) {
		stock_gpa = find_stock_gpa();
		if (!stock_gpa) {
			fprintf(stderr, "godot_mali_fix: no eglGetProcAddress in Rockchip's libmali (is %s stock's?)\n", STOCK_EGL);
			return NULL;
		}
		if (is_godot()) fprintf(stderr, "godot_mali_fix: Godot's instanced draws wait for the GPU (Mali draw fix)\n");
	}
	proc_fn p = stock_gpa(name);
	if (!p || !name || !is_godot()) return p;
	if (!stock_finish) stock_finish = (finish_fn)stock_gpa("glFinish");
	if (!stock_finish) return p;
	if (!strcmp(name, "glDrawElementsInstanced")) {
		stock_draw_elements_instanced = (draw_elements_instanced_fn)p;
		return (proc_fn)draw_elements_instanced;
	}
	if (!strcmp(name, "glDrawArraysInstanced")) {
		stock_draw_arrays_instanced = (draw_arrays_instanced_fn)p;
		return (proc_fn)draw_arrays_instanced;
	}
	return p;
}
