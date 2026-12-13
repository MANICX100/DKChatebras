#include "theme.h"

bool dk_light;
static bool system_light;

#ifdef DK_HAVE_SD_BUS
#include <dlfcn.h>
#include <string.h>
#include <systemd/sd-bus.h>

#define PORTAL "org.freedesktop.portal.Desktop"
#define PATH_DESKTOP "/org/freedesktop/portal/desktop"
#define SETTINGS "org.freedesktop.portal.Settings"
#define APPEARANCE "org.freedesktop.appearance"
#define SCHEME "color-scheme"

/* Owned by the X11 thread. Keep tracking the OS even during an override. */
static sd_bus *bus;
static void *library;

/* Use the system headers for signatures, without requiring libsystemd at launch. */
static struct {
    __typeof__(&sd_bus_call_method_async) call_method_async;
    __typeof__(&sd_bus_close_unref) close_unref;
    __typeof__(&sd_bus_get_events) get_events;
    __typeof__(&sd_bus_get_fd) get_fd;
    __typeof__(&sd_bus_get_timeout) get_timeout;
    __typeof__(&sd_bus_match_signal_async) match_signal_async;
    __typeof__(&sd_bus_message_enter_container) message_enter_container;
    __typeof__(&sd_bus_message_is_signal) message_is_signal;
    __typeof__(&sd_bus_message_read) message_read;
    __typeof__(&sd_bus_open_user) open_user;
    __typeof__(&sd_bus_process) process;
} api;

static int read_scheme(sd_bus_message *msg, void *data, sd_bus_error *err) {
    (void)data;
    (void)err;
    if (api.message_is_signal(msg, SETTINGS, "SettingChanged")) {
        const char *ns, *key;
        if (api.message_read(msg, "ss", &ns, &key) <= 0 ||
            strcmp(ns, APPEARANCE) || strcmp(key, SCHEME)) return 0;
    } else {
        /* The widely supported Read method wraps the setting in another variant. */
        api.message_enter_container(msg, 'v', "v");
    }
    uint32_t scheme;
    if (api.message_read(msg, "v", "u", &scheme) > 0 && scheme <= 2)
        system_light = scheme != 1;
    return 0;
}

void dk_theme_stop(void) {
    if (bus) bus = api.close_unref(bus);
    if (library) dlclose(library);
    library = NULL;
}

void dk_theme_start(void) {
    library = dlopen("libsystemd.so.0", RTLD_NOW | RTLD_LOCAL);
    if (!library) return;
#define LOAD(name) do { \
    api.name = (__typeof__(api.name))dlsym(library, "sd_bus_" #name); \
    if (!api.name) { dk_theme_stop(); return; } \
} while (0)
    LOAD(call_method_async);
    LOAD(close_unref);
    LOAD(get_events);
    LOAD(get_fd);
    LOAD(get_timeout);
    LOAD(match_signal_async);
    LOAD(message_enter_container);
    LOAD(message_is_signal);
    LOAD(message_read);
    LOAD(open_user);
    LOAD(process);
#undef LOAD
    if (api.open_user(&bus) < 0) {
        dk_theme_stop();
        return;
    }
    if (api.match_signal_async(bus, NULL, PORTAL, PATH_DESKTOP, SETTINGS,
                               "SettingChanged", read_scheme, NULL, NULL) < 0 ||
        api.call_method_async(bus, NULL, PORTAL, PATH_DESKTOP, SETTINGS,
                              "Read", read_scheme, NULL, "ss", APPEARANCE, SCHEME) < 0)
        dk_theme_stop();
}

static void process_events(void) {
    if (bus) {
        int result;
        do { result = api.process(bus, NULL); } while (result > 0);
        if (result < 0) dk_theme_stop();
    }
}

void dk_theme_poll(struct pollfd *fd, int *timeout_ms, uint64_t now_ms) {
    fd->fd = -1;
    if (!bus) return;
    int events = api.get_events(bus);
    uint64_t deadline;
    if (events < 0 || api.get_timeout(bus, &deadline) < 0) {
        dk_theme_stop();
        return;
    }
    fd->fd = api.get_fd(bus);
    fd->events = (short)events;
    if (deadline != UINT64_MAX) {
        uint64_t end_ms = (deadline + 999) / 1000;
        uint64_t wait = end_ms > now_ms ? end_ms - now_ms : 0;
        if (wait <= INT32_MAX && (*timeout_ms < 0 || (int)wait < *timeout_ms))
            *timeout_ms = (int)wait;
    }
}

#else
void dk_theme_start(void) {}
void dk_theme_stop(void) {}
static void process_events(void) {}
void dk_theme_poll(struct pollfd *fd, int *timeout_ms, uint64_t now_ms) {
    (void)timeout_ms;
    (void)now_ms;
    fd->fd = -1;
}
#endif

bool dk_theme_dispatch(DkTheme mode) {
    process_events();
    bool before = dk_light;
    dk_light = mode == DK_LIGHT || (mode == DK_SYSTEM && system_light);
    return dk_light != before;
}
