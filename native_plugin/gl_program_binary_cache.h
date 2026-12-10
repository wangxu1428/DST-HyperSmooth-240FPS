#pragma once

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <mutex>
#include <memory>
#include <string>
#include <thread>
#include <unordered_map>
#include <utility>
#include <vector>

namespace hs_gl_binary {

enum class State : uint8_t { Disabled, Empty, Candidate, ValidateKey, TryProgramBinary, Hit, SourceFallback };
inline constexpr uint32_t kSchema = 1;
inline constexpr uint64_t kMaxPayload = 16u * 1024u * 1024u;
inline constexpr uint64_t kMaxTotalBytes = 64u * 1024u * 1024u;
inline constexpr uint32_t kMaxFiles = 256;
using Digest = std::array<uint8_t, 32>;

class Sha256 {
    static constexpr uint32_t K[64] = {
        0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
        0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
        0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
        0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
        0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
        0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
        0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
        0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2 };
    static uint32_t R(uint32_t x, int n) { return (x >> n) | (x << (32 - n)); }
public:
    static Digest Hash(const void* data, size_t n) noexcept {
        uint32_t h[8]={0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19};
        const uint8_t* p=static_cast<const uint8_t*>(data); uint64_t bits=static_cast<uint64_t>(n)*8;
        const size_t blocks=(n+9+63)/64;
        for(size_t b=0;b<blocks;++b){ uint8_t x[64]{}; size_t off=b*64, take=(off<n)?std::min<size_t>(64,n-off):0;
            if(take) std::memcpy(x,p+off,take);
            if(off<=n && n<off+64) x[n-off]=0x80;
            if(b+1==blocks) for(int i=0;i<8;++i)x[63-i]=static_cast<uint8_t>(bits>>(8*i));
            uint32_t w[64]; for(int i=0;i<16;++i)w[i]=(uint32_t(x[i*4])<<24)|(uint32_t(x[i*4+1])<<16)|(uint32_t(x[i*4+2])<<8)|x[i*4+3];
            for(int i=16;i<64;++i){uint32_t a=R(w[i-15],7)^R(w[i-15],18)^(w[i-15]>>3),c=R(w[i-2],17)^R(w[i-2],19)^(w[i-2]>>10);w[i]=w[i-16]+a+w[i-7]+c;}
            uint32_t a=h[0],c=h[1],d=h[2],e=h[3],f=h[4],g=h[5],q=h[6],z=h[7];
            for(int i=0;i<64;++i){uint32_t t1=z+(R(f,6)^R(f,11)^R(f,25))+((f&g)^(~f&q))+K[i]+w[i],t2=(R(a,2)^R(a,13)^R(a,22))+((a&c)^(a&d)^(c&d));z=q;q=g;g=f;f=e+t1;e=d;d=c;c=a;a=t1+t2;}
            h[0]+=a;h[1]+=c;h[2]+=d;h[3]+=e;h[4]+=f;h[5]+=g;h[6]+=q;h[7]+=z;
        }
        Digest out{}; for(int i=0;i<8;++i)for(int j=0;j<4;++j)out[i*4+j]=static_cast<uint8_t>(h[i]>>(24-8*j)); return out;
    }
};

struct KeyInput {
    std::vector<std::pair<uint32_t,std::string>> stages; // order is significant
    std::string glslVersion, attributeBindings, gameVersion, pluginVersion, vendor, renderer, glVersion, driverVersion;
};
inline Digest MakeKey(const KeyInput& in) {
    if(in.stages.empty()||in.glslVersion.empty()||in.gameVersion.empty()||in.pluginVersion.empty()||in.vendor.empty()||in.renderer.empty()||in.glVersion.empty()||in.driverVersion.empty()||in.stages.size()>UINT32_MAX) return {};
    size_t total=sizeof(uint32_t);
    auto addSize=[&](size_t n){if(n>SIZE_MAX-8||total>SIZE_MAX-8-n)return false;total+=8+n;return true;};
    for(const auto& s:in.stages)if(s.second.empty()||!addSize(sizeof(s.first))||!addSize(s.second.size()))return {};
    if(!addSize(in.glslVersion.size())||!addSize(in.attributeBindings.size())||!addSize(in.gameVersion.size())||!addSize(in.pluginVersion.size())||!addSize(in.vendor.size())||!addSize(in.renderer.size())||!addSize(in.glVersion.size())||!addSize(in.driverVersion.size()))return {};
    uint8_t* bytes=static_cast<uint8_t*>(std::malloc(total));if(!bytes)return {};
    size_t at=0;auto add=[&](const void* p,size_t n){uint64_t z=n;for(int i=0;i<8;++i)bytes[at++]=static_cast<uint8_t>(z>>(i*8));if(n){std::memcpy(bytes+at,p,n);at+=n;}};
    const uint32_t count=static_cast<uint32_t>(in.stages.size());std::memcpy(bytes+at,&count,sizeof(count));at+=sizeof(count);
    for(const auto& s:in.stages){add(&s.first,sizeof(s.first));add(s.second.data(),s.second.size());}
    add(in.glslVersion.data(),in.glslVersion.size());add(in.attributeBindings.data(),in.attributeBindings.size());add(in.gameVersion.data(),in.gameVersion.size());add(in.pluginVersion.data(),in.pluginVersion.size());add(in.vendor.data(),in.vendor.size());add(in.renderer.data(),in.renderer.size());add(in.glVersion.data(),in.glVersion.size());add(in.driverVersion.data(),in.driverVersion.size());
    Digest key=Sha256::Hash(bytes,at);std::free(bytes);return key;
}
inline bool ValidKey(const Digest& key) noexcept { for(uint8_t b:key) if(b) return true; return false; }
struct RecordHeader { char magic[8]; uint32_t schema; uint32_t format; uint64_t length; uint8_t key[32]; uint8_t checksum[32]; };
inline constexpr char kMagic[8]={'H','S','G','L','B','I','N','1'};
class ProgramBinaryCache {
    struct Job {
        std::wstring root;
        Digest key{};
        uint32_t format=0;
        std::shared_ptr<const std::vector<uint8_t>> payload;
        bool purge=false;
        BY_HANDLE_FILE_INFORMATION oldInfo{};
        bool haveOldInfo=false;
    };
    struct Queue {
        std::mutex mutex;
        std::condition_variable wake;
        std::deque<Job> jobs;
        size_t queuedBytes=0;
        bool started=false;
        HMODULE moduleReference=nullptr;
    };
    struct MemoryEntry { Digest key{}; uint32_t format=0; std::shared_ptr<const std::vector<uint8_t>> payload; };
    struct CandidateContext {
        State state=State::Empty;
        Digest key{};
        bool loaded=false;
        BY_HANDLE_FILE_INFORMATION info{};
        bool infoValid=false;
    };
    struct Timings {
        std::atomic<uint64_t> cacheReadMicros{0};
        std::atomic<uint64_t> hashMicros{0};
        std::atomic<uint64_t> asyncEnqueueMicros{0};
    };
    struct ReadTimer {
        std::atomic<uint64_t>& target;
        std::chrono::steady_clock::time_point start=std::chrono::steady_clock::now();
        explicit ReadTimer(std::atomic<uint64_t>& value):target(value){}
        ~ReadTimer(){target.fetch_add(static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-start).count()),std::memory_order_relaxed);}
    };
    std::wstring root_;
    bool enabled_=true;
    uint64_t instanceId_=0;
    mutable std::mutex memoryMutex_;
    mutable std::vector<MemoryEntry> memory_;
    mutable size_t memoryBytes_=0;
    Timings timings_{};

    static uint64_t NextInstanceId() noexcept { static std::atomic<uint64_t> next{1};return next.fetch_add(1,std::memory_order_relaxed); }
    static std::unordered_map<uint64_t,CandidateContext>& ThreadStates() { thread_local std::unordered_map<uint64_t,CandidateContext> states;return states; }
    CandidateContext& Context() { return ThreadStates()[instanceId_]; }
    static constexpr size_t kMaxQueuedJobs=8;
    static constexpr size_t kMaxQueuedBytes=32u*1024u*1024u;
    static Queue* AsyncQueue() noexcept { static Queue q;return &q; }
    static std::wstring PathFor(const std::wstring& root,const Digest& key) {
        static constexpr wchar_t hx[]=L"0123456789abcdef"; std::wstring p=root+L"\\";
        for(uint8_t b:key){p.push_back(hx[b>>4]);p.push_back(hx[b&15]);} p+=L".glb";return p;
    }
    std::wstring Path(const Digest& key) const { return PathFor(root_,key); }
    static HANDLE LockRoot(const std::wstring& root,OVERLAPPED& ov) {
        HANDLE h=CreateFileW((root+L"\\cache.lock").c_str(),GENERIC_READ|GENERIC_WRITE,FILE_SHARE_READ|FILE_SHARE_WRITE,nullptr,OPEN_ALWAYS,FILE_ATTRIBUTE_HIDDEN,nullptr);
        if(h==INVALID_HANDLE_VALUE)return h;ov={};
        if(!LockFileEx(h,LOCKFILE_EXCLUSIVE_LOCK,0,1,0,&ov)){CloseHandle(h);return INVALID_HANDLE_VALUE;}return h;
    }
    static void PurgeNow(const std::wstring& root,const Digest& key,const BY_HANDLE_FILE_INFORMATION* oldInfo) {
        OVERLAPPED ov{};HANDLE lock=LockRoot(root,ov);if(lock==INVALID_HANDLE_VALUE)return;
        struct Unlock { HANDLE h; OVERLAPPED* ov; ~Unlock(){UnlockFileEx(h,0,1,0,ov);CloseHandle(h);} } unlock{lock,&ov};
        const std::wstring p=PathFor(root,key);
        if(!oldInfo) DeleteFileW(p.c_str());
        else {
            HANDLE f=CreateFileW(p.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,nullptr);
            if(f!=INVALID_HANDLE_VALUE){BY_HANDLE_FILE_INFORMATION now{};const bool same=GetFileInformationByHandle(f,&now)&&now.dwVolumeSerialNumber==oldInfo->dwVolumeSerialNumber&&now.nFileIndexHigh==oldInfo->nFileIndexHigh&&now.nFileIndexLow==oldInfo->nFileIndexLow;CloseHandle(f);if(same)DeleteFileW(p.c_str());}
        }
    }
    static bool WriteRecord(const Job& job) {
        const std::wstring& root=job.root;
        if(!CreateDirectoryW(root.c_str(),nullptr)&&GetLastError()!=ERROR_ALREADY_EXISTS)return false;
        OVERLAPPED ov{};HANDLE lock=LockRoot(root,ov);if(lock==INVALID_HANDLE_VALUE)return false;
        struct Unlock { HANDLE h; OVERLAPPED* ov; ~Unlock(){UnlockFileEx(h,0,1,0,ov);CloseHandle(h);} } unlock{lock,&ov};
        WIN32_FIND_DATAW stale{};HANDLE staleFind=FindFirstFileW((root+L"\\*.glb.tmp.*").c_str(),&stale);
        if(staleFind!=INVALID_HANDLE_VALUE){do{if(!(stale.dwFileAttributes&FILE_ATTRIBUTE_DIRECTORY))DeleteFileW((root+L"\\"+stale.cFileName).c_str());}while(FindNextFileW(staleFind,&stale));FindClose(staleFind);}
        WIN32_FIND_DATAW fd{};HANDLE find=FindFirstFileW((root+L"\\*.glb").c_str(),&fd);uint32_t files=0;uint64_t total=0;
        if(find!=INVALID_HANDLE_VALUE){do{if(!(fd.dwFileAttributes&FILE_ATTRIBUTE_DIRECTORY)){++files;total+=(uint64_t(fd.nFileSizeHigh)<<32)|fd.nFileSizeLow;}}while(FindNextFileW(find,&fd));FindClose(find);}
        const std::wstring dest=PathFor(root,job.key);const DWORD attr=GetFileAttributesW(dest.c_str());const bool exists=attr!=INVALID_FILE_ATTRIBUTES;
        const size_t payloadSize=job.payload?job.payload->size():0;
        if((!exists&&files>=kMaxFiles)||total+sizeof(RecordHeader)+payloadSize>kMaxTotalBytes)return false;
        RecordHeader h{};std::memcpy(h.magic,kMagic,8);h.schema=kSchema;h.format=job.format;h.length=payloadSize;std::memcpy(h.key,job.key.data(),32);
        const Digest sum=Sha256::Hash(job.payload->data(),payloadSize);std::memcpy(h.checksum,sum.data(),32);
        const std::wstring tmp=dest+L".tmp."+std::to_wstring(GetCurrentProcessId())+L"."+std::to_wstring(GetCurrentThreadId());
        HANDLE f=CreateFileW(tmp.c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);if(f==INVALID_HANDLE_VALUE)return false;
        DWORD wrote=0;bool ok=WriteFile(f,&h,sizeof(h),&wrote,nullptr)&&wrote==sizeof(h);if(ok)ok=WriteFile(f,job.payload->data(),static_cast<DWORD>(payloadSize),&wrote,nullptr)&&wrote==payloadSize;if(ok)ok=FlushFileBuffers(f)!=FALSE;CloseHandle(f);
        if(!ok){DeleteFileW(tmp.c_str());return false;}if(!MoveFileExW(tmp.c_str(),dest.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)){DeleteFileW(tmp.c_str());return false;}return true;
    }
    static void Worker(Queue* q) noexcept {
        for(;;){
            Job job;
            {
                std::unique_lock<std::mutex> lock(q->mutex);
                if(!q->wake.wait_for(lock,std::chrono::seconds(2),[q](){return !q->jobs.empty();})){
                    HMODULE module=q->moduleReference;q->moduleReference=nullptr;q->started=false;lock.unlock();
                    if(module)FreeLibraryAndExitThread(module,0);
                    return;
                }
                job=std::move(q->jobs.front());q->queuedBytes-=job.payload?job.payload->size():0;q->jobs.pop_front();
            }
            if(job.purge)PurgeNow(job.root,job.key,job.haveOldInfo?&job.oldInfo:nullptr);else (void)WriteRecord(job);
        }
    }
    static bool Enqueue(Job&& job) noexcept {
        Queue* q=AsyncQueue();if(!q)return false;
        std::unique_lock<std::mutex> lock(q->mutex,std::try_to_lock);if(!lock.owns_lock())return false;
        if(!q->started){
            HMODULE module=nullptr;
            if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,reinterpret_cast<LPCWSTR>(&Worker),&module))return false;
            std::thread([q](){Worker(q);}).detach();
            q->moduleReference=module;q->started=true;
        }
        const size_t bytes=job.payload?job.payload->size():0;
        if(job.purge&&q->jobs.size()>=kMaxQueuedJobs){
            auto it=std::find_if(q->jobs.begin(),q->jobs.end(),[](const Job& queued){return !queued.purge;});
            if(it!=q->jobs.end()){q->queuedBytes-=it->payload?it->payload->size():0;q->jobs.erase(it);}
        }
        if(q->jobs.size()>=kMaxQueuedJobs||bytes>kMaxQueuedBytes-q->queuedBytes)return false;
        q->jobs.push_back(std::move(job));q->queuedBytes+=bytes;
        lock.unlock();q->wake.notify_one();return true;
    }
    void Remember(const Digest& key,uint32_t format,const std::shared_ptr<const std::vector<uint8_t>>& payload) {
        const size_t length=payload->size();MemoryEntry entry;entry.key=key;entry.format=format;entry.payload=payload;
        std::lock_guard<std::mutex> lock(memoryMutex_);
        for(auto it=memory_.begin();it!=memory_.end();++it)if(it->key==key){memoryBytes_-=it->payload->size();memory_.erase(it);break;}
        while(!memory_.empty()&&(memory_.size()>=kMaxFiles||memoryBytes_+length>kMaxTotalBytes)){memoryBytes_-=memory_.front().payload->size();memory_.erase(memory_.begin());}
        memoryBytes_+=length;memory_.push_back(std::move(entry));
    }
    bool FindMemory(const Digest& key,uint32_t& format,std::vector<uint8_t>& payload) {
        std::shared_ptr<const std::vector<uint8_t>> found;
        {
            std::lock_guard<std::mutex> lock(memoryMutex_);
            for(auto it=memory_.begin();it!=memory_.end();++it)if(it->key==key){format=it->format;found=it->payload;MemoryEntry entry=std::move(*it);memory_.erase(it);memory_.push_back(std::move(entry));break;}
        }
        if(!found)return false;payload=*found;return true;
    }
    void ForgetMemory(const Digest& key) const noexcept {
        std::lock_guard<std::mutex> lock(memoryMutex_);for(auto it=memory_.begin();it!=memory_.end();++it)if(it->key==key){memoryBytes_-=it->payload->size();memory_.erase(it);return;}
    }
public:
    struct TimingSnapshot { uint64_t cacheReadMicros=0; uint64_t hashMicros=0; uint64_t asyncEnqueueMicros=0; };
    explicit ProgramBinaryCache(std::wstring root,bool enabled=true):root_(std::move(root)),enabled_(enabled),instanceId_(NextInstanceId()){}
    State GetState() const noexcept {
        const auto& states=ThreadStates();const auto it=states.find(instanceId_);
        return it==states.end()?(enabled_?State::Empty:State::Disabled):it->second.state;
    }
    TimingSnapshot GetTimings() const noexcept { return {timings_.cacheReadMicros.load(std::memory_order_relaxed),timings_.hashMicros.load(std::memory_order_relaxed),timings_.asyncEnqueueMicros.load(std::memory_order_relaxed)}; }
    void RecordHashMicros(uint64_t micros) noexcept { timings_.hashMicros.fetch_add(micros,std::memory_order_relaxed); }
    void SourceFallback() noexcept {
        CandidateContext& ctx=Context();
        if(ctx.state==State::TryProgramBinary&&ctx.loaded){
            ForgetMemory(ctx.key);
            Job job{};job.root=root_;job.key=ctx.key;job.purge=true;job.oldInfo=ctx.info;job.haveOldInfo=ctx.infoValid;
            (void)Enqueue(std::move(job));ctx.loaded=false;ctx.infoValid=false;
        }
        ctx.state=State::SourceFallback;
    }
    bool TryLoad(const Digest& expected,uint32_t& format,std::vector<uint8_t>& payload) {
        CandidateContext& ctx=Context();
        if(!enabled_){ctx.state=State::Disabled;return false;}if(!ValidKey(expected)){ctx.state=State::SourceFallback;return false;}
        ctx.state=State::Candidate;ctx.key=expected;ctx.loaded=false;ctx.state=State::ValidateKey;
        if(FindMemory(expected,format,payload)){ctx.loaded=true;ctx.infoValid=false;ctx.state=State::TryProgramBinary;return true;}
        ReadTimer readTimer(timings_.cacheReadMicros);
        HANDLE f=CreateFileW(Path(expected).c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,nullptr);
        if(f==INVALID_HANDLE_VALUE){ctx.state=State::SourceFallback;return false;}
        LARGE_INTEGER sz{};RecordHeader h{};DWORD got=0;BY_HANDLE_FILE_INFORMATION openedInfo{};const bool haveOpenedInfo=GetFileInformationByHandle(f,&openedInfo)!=FALSE;
        bool ok=GetFileSizeEx(f,&sz)&&sz.QuadPart>=static_cast<LONGLONG>(sizeof(h))&&sz.QuadPart<=static_cast<LONGLONG>(sizeof(h)+kMaxPayload)&&ReadFile(f,&h,sizeof(h),&got,nullptr)&&got==sizeof(h);
        if(ok)ok=std::memcmp(h.magic,kMagic,8)==0&&h.schema==kSchema&&h.format!=0&&h.length>0&&h.length<=kMaxPayload&&sz.QuadPart==static_cast<LONGLONG>(sizeof(h)+h.length)&&std::memcmp(h.key,expected.data(),32)==0;
        if(ok){payload.resize(static_cast<size_t>(h.length));Digest recorded{};std::memcpy(recorded.data(),h.checksum,recorded.size());ok=ReadFile(f,payload.data(),static_cast<DWORD>(payload.size()),&got,nullptr)&&got==payload.size();if(ok){const auto start=std::chrono::steady_clock::now();ok=Sha256::Hash(payload.data(),payload.size())==recorded;timings_.hashMicros.fetch_add(static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-start).count()),std::memory_order_relaxed);}}
        CloseHandle(f);
        if(!ok){payload.clear();Job purge{};purge.root=root_;purge.key=expected;purge.purge=true;purge.oldInfo=openedInfo;purge.haveOldInfo=haveOpenedInfo;(void)Enqueue(std::move(purge));ctx.state=State::SourceFallback;return false;}
        format=h.format;ctx.key=expected;ctx.info=openedInfo;ctx.infoValid=haveOpenedInfo;ctx.loaded=true;ctx.state=State::TryProgramBinary;return true;
    }
    bool ValidateProgram(bool glProgramBinarySucceeded,bool linkStatus) noexcept {
        CandidateContext& ctx=Context();
        if(ctx.state!=State::TryProgramBinary)return false;
        if(!glProgramBinarySucceeded||!linkStatus){SourceFallback();return false;}
        ctx.loaded=false;ctx.infoValid=false;ctx.state=State::Hit;return true;
    }
    bool Store(const Digest& key,uint32_t format,const void* bytes,size_t length) {
        const auto start=std::chrono::steady_clock::now();
        if(!enabled_||!ValidKey(key)||format==0||!bytes||length==0||length>kMaxPayload)return false;
        auto owned=std::make_shared<std::vector<uint8_t>>(length);std::memcpy(owned->data(),bytes,length);
        std::shared_ptr<const std::vector<uint8_t>> payload=owned;Remember(key,format,payload);
        Job job{};job.root=root_;job.key=key;job.format=format;job.payload=std::move(payload);
        const bool queued=Enqueue(std::move(job));timings_.asyncEnqueueMicros.fetch_add(static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-start).count()),std::memory_order_relaxed);return queued;
    }
    void Invalidate(const Digest& key) const {
        ForgetMemory(key);
        Job job{};job.root=root_;job.key=key;job.purge=true;(void)Enqueue(std::move(job));
    }
};
static_assert(sizeof(RecordHeader)==88,"binary cache record header layout");
} // namespace hs_gl_binary
