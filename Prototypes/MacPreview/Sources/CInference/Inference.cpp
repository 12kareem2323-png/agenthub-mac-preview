// Copyright 2026 Karim Eldamaty. Apache-2.0. Optional pinned llama.cpp adapter.
#include "AHInference.h"
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <memory>
#include <mutex>
#include <new>
#include <mach/mach.h>
#include <sys/sysctl.h>
#include <unistd.h>

using Clock = std::chrono::steady_clock;

struct AHWork {
    std::atomic<bool> cancelled{false};
    std::atomic<uint64_t> peak{0};
    uint64_t baseline = 0;
    uint64_t limit = 0;
    Clock::time_point deadline;
    std::atomic<int> reason{0};
    std::atomic<int64_t> nextSample{0};
};

AHWork *ah_new() { return new (std::nothrow) AHWork(); }
void ah_cancel(AHWork *w) { if (w) w->cancelled = true; }
void ah_release(AHWork *w) { delete w; }
uint64_t ah_peak_growth(const AHWork *w) { return w ? w->peak.load() : 0; }

uint64_t ah_headroom() {
    vm_statistics64_data_t vm{};
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    mach_port_t host = mach_host_self();
    kern_return_t result = host_statistics64(host, HOST_VM_INFO64,
        reinterpret_cast<host_info64_t>(&vm), &count);
    mach_port_deallocate(mach_task_self(), host);
    if (result != KERN_SUCCESS) return 0;
    // Speculative pages are already included in free_count.
    return (uint64_t(vm.free_count) + vm.inactive_count) * uint64_t(vm_page_size);
}

bool ah_pressure_ok() {
    int level = 0;
    size_t count = sizeof(level);
    return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &count, nullptr, 0) == 0
        && count == sizeof(level) && level == 1;
}

#ifndef AH_NATIVE
bool ah_available() { return false; }
int32_t ah_generate(AHWork *, int, const char *, int32_t, int32_t, int32_t,
                    uint64_t, int32_t, char *, int32_t) { return AH_UNAVAILABLE; }
#else
#include <llama.h>
#include <vector>

bool ah_available() { return true; }

namespace {
uint64_t usage() {
    task_vm_info_data_t vm{};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, reinterpret_cast<task_info_t>(&vm), &count)
            != KERN_SUCCESS) return 0;
    return std::max<uint64_t>(vm.resident_size, vm.phys_footprint);
}

// Both the load progress and the CPU graph abort callbacks consult this guard.
// A budget is an admission bound plus a sampled stop, not an OS allocation limit.
bool stop(void *data) {
    auto &w = *static_cast<AHWork *>(data);
    if (w.reason.load()) return true;
    const auto now = Clock::now();
    if (w.cancelled.load()) w.reason = AH_CANCELLED;
    else if (now >= w.deadline) w.reason = AH_TIMEOUT;
    else {
        int64_t time = std::chrono::duration_cast<std::chrono::milliseconds>(now.time_since_epoch()).count();
        auto next = w.nextSample.load();
        if (time >= next && w.nextSample.compare_exchange_strong(next, time + 40)) {
            const auto used = usage();
            const auto growth = used > w.baseline ? used - w.baseline : 0;
            if (growth > w.peak.load()) w.peak = growth;
            if (!used || growth > w.limit || !ah_pressure_ok()) w.reason = AH_CAP;
        }
    }
    return w.reason.load() != 0;
}

bool progress(float, void *state) { return !stop(state); }
void discardLog(enum ggml_log_level, const char *, void *) {}
std::mutex onlyOne;
std::once_flag startup;
} // namespace

int32_t ah_generate(AHWork *w, int fd, const char *prompt, int32_t bytes, int32_t tokens,
                    int32_t threads, uint64_t growth_limit, int32_t seconds,
                    char *out, int32_t capacity) try {
    if (!w || !prompt || !out || fd < 0 || bytes <= 0 || bytes > 8192 || capacity < 1 ||
        tokens < 1 || tokens > 160 || threads < 1 || threads > 4 ||
        !growth_limit || seconds < 1 || seconds > 240) return AH_INPUT;
    std::unique_lock<std::mutex> lock(onlyOne, std::try_to_lock);
    if (!lock.owns_lock()) return AH_BUSY;
    w->baseline = usage();
    if (!w->baseline) return AH_CAP;
    w->limit = growth_limit;
    w->deadline = Clock::now() + std::chrono::seconds(seconds);
    if (stop(w)) return w->reason.load();

    std::call_once(startup, [] {
        llama_log_set(discardLog, nullptr);
        llama_backend_init();
    });
    const int owned = fcntl(fd, F_DUPFD_CLOEXEC, 0);
    if (owned < 0) return AH_LOAD;
    std::unique_ptr<FILE,decltype(&fclose)> file(fdopen(owned,"rb"), fclose);
    if (!file) { close(owned); return AH_LOAD; }
    if (fseek(file.get(),0,SEEK_SET)) return AH_LOAD;

    auto mp = llama_model_default_params();
    mp.n_gpu_layers = 0;
    // One short task per load. Keep mapped weights in their original layout.
    mp.use_extra_bufts = false;
    mp.load_mode = LLAMA_LOAD_MODE_MMAP;
    mp.progress_callback = progress;
    mp.progress_callback_user_data = w;
    std::unique_ptr<llama_model,decltype(&llama_model_free)> model(
        llama_model_load_from_file_ptr(file.get(), mp), llama_model_free);
    if (stop(w)) return w->reason.load();
    if (!model) return AH_LOAD;
    const llama_vocab *vocab = llama_model_get_vocab(model.get());
    if (!vocab) return AH_LOAD;
    std::vector<llama_token> ids(1024);
    int n = llama_tokenize(vocab, prompt, bytes, ids.data(), int(ids.size()), true, true);
    if (n <= 0 || n > 1024 - tokens) return AH_INPUT;

    auto cp = llama_context_default_params();
    cp.n_ctx = 1024;
    cp.n_batch = 128;
    cp.n_ubatch = 64;
    cp.n_threads = cp.n_threads_batch = threads;
    cp.offload_kqv = false;
    cp.abort_callback = stop;
    cp.abort_callback_data = w;
    std::unique_ptr<llama_context,decltype(&llama_free)> ctx(llama_init_from_model(model.get(),cp), llama_free);
    if (stop(w)) return w->reason.load();
    if (!ctx) return AH_LOAD;
    std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)> sampler(llama_sampler_init_greedy(),llama_sampler_free);
    std::unique_ptr<llama_batch_ext,decltype(&llama_batch_ext_free)> batch(llama_batch_ext_init(ctx.get()),llama_batch_ext_free);
    if (!sampler || !batch) return AH_DECODE;

    int32_t pos = 0, length = 0;
    auto evaluate = [&](llama_token *input, int count, bool last) -> bool {
        llama_batch_ext_clear(batch.get());
        for (int i = 0; i < count; ++i) {
            const int j = llama_batch_ext_add_token(batch.get(), 0, input[i]);
            if (j < 0 || !llama_batch_ext_set_pos(batch.get(), j, &pos) ||
                !llama_batch_ext_set_output_logits(batch.get(), j, last && i == count - 1)) return false;
            ++pos;
        }
        return !stop(w) && llama_process(ctx.get(), LLAMA_PROCESS_TYPE_DECODE, batch.get()) == 0;
    };
    while (pos < n) {
        int count = std::min(128, n - pos);
        if (!evaluate(ids.data()+pos, count, pos+count == n)) return stop(w) ? w->reason.load() : AH_DECODE;
    }
    for (int i = 0; i < tokens; ++i) {
        if (stop(w)) return w->reason.load();
        llama_token token = llama_sampler_sample(sampler.get(),ctx.get(),-1);
        if (llama_vocab_is_eog(vocab,token)) return length > 0 ? length : AH_DECODE;
        if (token == LLAMA_TOKEN_NULL) return AH_DECODE;
        int piece = llama_token_to_piece(vocab,token,out+length,capacity-length,0,false);
        if (piece < 0 || piece > capacity-length) return AH_LIMIT;
        length += piece;
        if (!evaluate(&token,1,true)) return stop(w) ? w->reason.load() : AH_DECODE;
    }
    // An unfinished response is never presented as a complete draft.
    return AH_LIMIT;
} catch (...) {
    return AH_DECODE;
}
#endif
