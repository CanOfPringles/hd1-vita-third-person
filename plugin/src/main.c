/*
 * HELLDIVERS (PS Vita, PCSA00134 v1.xx update) - Third Person Lite loader.
 *
 * Hooks LuaJIT's lua_loadx inside the game's eboot. When the game loads the
 * bytecode of a script we replace (identified by the chunk name stored in the
 * bytecode header), our bytecode is fed to LuaJIT instead. Nothing on the
 * memory card is modified.
 *
 * Safety: the hook is only installed if the code at the hook address matches
 * the exact bytes of the eboot this was built against.
 */
#include <psp2/kernel/modulemgr.h>
#include <psp2/kernel/clib.h>
#include <psp2/io/fcntl.h>
#include <taihen.h>

#include "scripts.h" /* generated: tpv_scripts[], TPV_NUM_SCRIPTS */

#define LOG_PATH "ux0:data/tpv_log.txt"

/* lua_loadx(L, reader, data, chunkname, mode) in eboot segment 0 */
#define LUA_LOADX_OFFSET 0x8b1e
/* Position-independent instructions only (the movw/movt in between hold an
 * absolute address that relocation may change). */
static const unsigned char LUA_LOADX_PROLOGUE[] = {
	0x2d, 0xe9, 0xf0, 0x41, /* push.w {r4, r5, r6, r7, r8, lr} */
	0x9e, 0xb0              /* sub sp, #0x78 */
};
#define LUA_LOADX_BODY_OFFSET 0x0e
static const unsigned char LUA_LOADX_BODY[] = {
	0xd8, 0xf8, 0x00, 0x40, /* ldr.w r4, [r8] */
	0x1c, 0x94,             /* str r4, [sp, #0x70] */
	0x0e, 0x91,             /* str r1, [sp, #0x38] */
	0x24, 0x9d,             /* ldr r5, [sp, #0x90] */
	0x04, 0x1c,             /* adds r4, r0, #0 */
	0x0f, 0x92,             /* str r2, [sp, #0x3c] */
	0x00, 0x2b,             /* cmp r3, #0 */
	0x03, 0xd1              /* bne #+6 */
};

typedef const char *(*lua_Reader)(void *L, void *data, unsigned int *size);

static tai_hook_ref_t g_loadx_ref;
static SceUID g_hook_uid = -1;
static int g_replaced[TPV_NUM_SCRIPTS];

static void log_line(const char *msg)
{
	SceUID fd = sceIoOpen(LOG_PATH, SCE_O_WRONLY | SCE_O_CREAT | SCE_O_APPEND, 0666);
	if (fd < 0)
		return;
	sceIoWrite(fd, msg, sceClibStrnlen(msg, 512));
	sceIoWrite(fd, "\n", 1);
	sceIoClose(fd);
}

static void save_file(const char *path, const void *buf, unsigned int size)
{
	SceUID fd = sceIoOpen(path, SCE_O_WRONLY | SCE_O_CREAT | SCE_O_TRUNC, 0666);
	if (fd < 0)
		return;
	sceIoWrite(fd, buf, size);
	sceIoClose(fd);
}

static unsigned int fnv1a(const unsigned char *b, unsigned int n)
{
	unsigned int h = 0x811C9DC5u;
	for (unsigned int i = 0; i < n; i++) {
		h ^= b[i];
		h *= 0x01000193u;
	}
	return h;
}

/* Returns the index of the script whose chunk name matches, or -1. */
static int match_script(const unsigned char *buf, unsigned int size)
{
	/* LuaJIT 2.0 dump: ESC 'L' 'J' 0x01, flags (uleb128), [name len, name] */
	if (size < 6 || buf[0] != 0x1b || buf[1] != 'L' || buf[2] != 'J' || buf[3] != 0x01)
		return -1;
	if (buf[4] & 0x80) /* flags always fit in one byte for 2.0 */
		return -1;
	if (buf[4] & 0x02) /* stripped: no chunk name */
		return -1;
	unsigned int name_len = buf[5];
	if (name_len & 0x80) /* our names are < 128 bytes */
		return -1;
	if (6 + name_len > size)
		return -1;
	for (int i = 0; i < TPV_NUM_SCRIPTS; i++) {
		const char *want = tpv_scripts[i].chunkname;
		unsigned int j = 0;
		while (j < name_len && want[j] && want[j] == (char)buf[6 + j])
			j++;
		if (j == name_len && want[j] == '\0')
			return i;
	}
	return -1;
}

struct reader_ctx {
	lua_Reader reader;
	void *data;
	int state; /* 0 = first call, 1 = pass-through, 2 = replaced (done) */
};

static const char *wrapped_reader(void *L, void *data, unsigned int *size)
{
	struct reader_ctx *ctx = (struct reader_ctx *)data;

	if (ctx->state == 2) {
		*size = 0;
		return 0;
	}
	if (ctx->state == 1)
		return ctx->reader(L, ctx->data, size);

	ctx->state = 1;
	const char *buf = ctx->reader(L, ctx->data, size);
	if (!buf || *size == 0)
		return buf;

	int idx = match_script((const unsigned char *)buf, *size);
	if (idx < 0)
		return buf;

	/* Only replace the exact script version this mod was built from. */
	if (*size != tpv_scripts[idx].orig_size || fnv1a((const unsigned char *)buf, *size) != tpv_scripts[idx].orig_hash) {
		if (!g_replaced[idx]) {
			g_replaced[idx] = 1;
			char line[200];
			sceClibSnprintf(line, sizeof(line), "SKIPPED %s: game has a different version (%u bytes, fnv 0x%08X); saved copy",
					tpv_scripts[idx].chunkname, *size, fnv1a((const unsigned char *)buf, *size));
			log_line(line);
			sceClibSnprintf(line, sizeof(line), "ux0:data/tpv_original_%d.bin", idx);
			save_file(line, buf, *size);
		}
		return buf;
	}

	ctx->state = 2;
	*size = tpv_scripts[idx].size;
	if (!g_replaced[idx]) {
		g_replaced[idx] = 1;
		char line[160];
		sceClibSnprintf(line, sizeof(line), "replaced %s (%u bytes)", tpv_scripts[idx].chunkname,
				tpv_scripts[idx].size);
		log_line(line);
	}
	return (const char *)tpv_scripts[idx].bytecode;
}

static int lua_loadx_hook(void *L, lua_Reader reader, void *data, const char *chunkname, const char *mode)
{
	struct reader_ctx ctx;
	ctx.reader = reader;
	ctx.data = data;
	ctx.state = 0;
	return TAI_CONTINUE(int, g_loadx_ref, L, wrapped_reader, &ctx, chunkname, mode);
}

int _start(SceSize argc, const void *args) __attribute__((weak, alias("module_start")));

int module_start(SceSize argc, const void *args)
{
	char line[160];
	tai_module_info_t tai_info;
	SceKernelModuleInfo mod_info;

	log_line("--- tpv " TPV_VERSION " start");

	tai_info.size = sizeof(tai_info);
	if (taiGetModuleInfo(TAI_MAIN_MODULE, &tai_info) < 0) {
		log_line("error: taiGetModuleInfo failed");
		return SCE_KERNEL_START_SUCCESS;
	}

	sceClibMemset(&mod_info, 0, sizeof(mod_info));
	mod_info.size = sizeof(mod_info);
	if (sceKernelGetModuleInfo(tai_info.modid, &mod_info) < 0) {
		log_line("error: sceKernelGetModuleInfo failed");
		return SCE_KERNEL_START_SUCCESS;
	}

	const unsigned char *text = (const unsigned char *)mod_info.segments[0].vaddr;
	sceClibSnprintf(line, sizeof(line), "module %s nid 0x%08X text %p", tai_info.name, tai_info.module_nid,
			(void *)text);
	log_line(line);

	if (sceClibMemcmp(text + LUA_LOADX_OFFSET, LUA_LOADX_PROLOGUE, sizeof(LUA_LOADX_PROLOGUE)) != 0 ||
	    sceClibMemcmp(text + LUA_LOADX_OFFSET + LUA_LOADX_BODY_OFFSET, LUA_LOADX_BODY, sizeof(LUA_LOADX_BODY)) != 0) {
		log_line("error: lua_loadx bytes do not match this game version; not hooking");
		return SCE_KERNEL_START_SUCCESS;
	}

	g_hook_uid = taiHookFunctionOffset(&g_loadx_ref, tai_info.modid, 0, LUA_LOADX_OFFSET, 1, lua_loadx_hook);
	sceClibSnprintf(line, sizeof(line), "hook lua_loadx: 0x%08X", g_hook_uid);
	log_line(line);

	return SCE_KERNEL_START_SUCCESS;
}

int module_stop(SceSize argc, const void *args)
{
	if (g_hook_uid >= 0)
		taiHookRelease(g_hook_uid, g_loadx_ref);
	return SCE_KERNEL_STOP_SUCCESS;
}
