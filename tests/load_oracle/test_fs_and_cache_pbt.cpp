#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <string>
#include <thread>
#include <vector>

#include "../../native_plugin/fs_neg_cache.h"
#include "../../native_plugin/gl_program_binary_cache.h"
#include "../../native_plugin/gpu_driver_compat.h"
#include "../../native_plugin/fast_json.h"
#include "../../native_plugin/async_save_commit.h"

namespace {
int gFailures=0;
#define CHECK(x) do { if(!(x)){std::cerr<<"FAIL line "<<__LINE__<<": " #x "\n";++gFailures;} } while(0)
std::string gDecoded;
void PushLuaString(void*,const char* p,size_t n){gDecoded.assign(p,n);}
DWORD WINAPI FakeTimeout(HANDLE,DWORD){return WAIT_TIMEOUT;}
DWORD WINAPI FakeFailedWait(HANDLE,DWORD){return WAIT_FAILED;}
std::wstring TempRoot(const wchar_t* leaf){wchar_t p[MAX_PATH]{};GetTempPathW(MAX_PATH,p);std::wstring d=p;d+=L"hs_load_oracle_";d+=std::to_wstring(GetCurrentProcessId());d+=L"_";d+=leaf;CreateDirectoryW(d.c_str(),nullptr);return d;}
bool ReadAll(const std::wstring& p,std::vector<uint8_t>& b){HANDLE f=CreateFileW(p.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);if(f==INVALID_HANDLE_VALUE)return false;LARGE_INTEGER n{};bool ok=GetFileSizeEx(f,&n)&&n.QuadPart>=0&&n.QuadPart<1024*1024;if(ok){b.resize(static_cast<size_t>(n.QuadPart));DWORD got=0;ok=ReadFile(f,b.data(),static_cast<DWORD>(b.size()),&got,nullptr)&&got==b.size();}CloseHandle(f);return ok;}
bool WriteAll(const std::wstring& p,const void* b,size_t n){HANDLE f=CreateFileW(p.c_str(),GENERIC_WRITE,0,nullptr,CREATE_ALWAYS,FILE_ATTRIBUTE_NORMAL,nullptr);if(f==INVALID_HANDLE_VALUE)return false;DWORD w=0;bool ok=WriteFile(f,b,static_cast<DWORD>(n),&w,nullptr)&&w==n;CloseHandle(f);return ok;}
void TestFsCache(){
    hs_fs_neg::NegativeStatCache c; const wchar_t* path=L"mods\\pbt_missing.tex";
    auto epoch=c.CaptureEpoch(); CHECK(epoch!=0); CHECK(!c.InsertIfEpoch(path,epoch,100,20,5)); CHECK(c.InsertIfEpoch(path,epoch,100,20,2)); CHECK(c.Lookup(path,101)); CHECK(!c.Lookup(path,120));
    const uint64_t beforeMutation=c.CaptureEpoch();{auto mutation=c.BeginMutation();CHECK(c.CaptureEpoch()==beforeMutation+1);}CHECK(c.CaptureEpoch()==beforeMutation+2);
    const auto stale=c.CaptureEpoch(); c.InvalidateAll(); CHECK(!c.InsertIfEpoch(path,stale,130,100)); CHECK(!c.Lookup(path,131));
    // Inject equal hashes but different full path to prove hashes cannot establish identity.
    const wchar_t* other=L"mods\\pbt_other.tex"; CHECK(c.InsertIfEpoch(path,c.CaptureEpoch(),200,100));
    for(size_t i=0;i<hs_fs_neg::kTableCap;++i) if(c.slots && c.slots[i].h1){std::wcscpy(c.slots[i].path,other);break;}
    CHECK(!c.Lookup(path,201));
    // Bounded four-way collision window: repeated inserts cannot exceed the table capacity or corrupt entries.
    hs_fs_neg::NegativeStatCache capacity;size_t inserted=0,rejected=0; for(uint32_t i=0;i<50000;++i){wchar_t p[80];swprintf_s(p,_countof(p),L"mods\\capacity_%u.tex",i);uint64_t ep=capacity.CaptureEpoch();if(capacity.InsertIfEpoch(p,ep,300,1000))++inserted;else ++rejected;}
    size_t occupied=0;for(size_t i=0;i<hs_fs_neg::kTableCap;++i)if(capacity.slots&&capacity.slots[i].h1)++occupied;CHECK(inserted>0&&rejected>0&&occupied<=hs_fs_neg::kTableCap);
    // Deterministic naive model property sequence: cached state agrees with modeled absence until mutation/expiry.
    uint64_t now=1000; bool absent=true; for(uint32_t i=0;i<10000;++i){now+=((i*17u)%7u);if(i%97==0){c.InvalidateAll();absent=(i%194!=0);}if(absent&&i%97!=0){auto ep=c.CaptureEpoch();CHECK(c.InsertIfEpoch(path,ep,now,50));}const bool expected=absent&&(i%97!=0);if(expected)CHECK(c.Lookup(path,now));else CHECK(!c.Lookup(path,now));}
    // Threaded lookup and invalidation smoke with stale insertion guarded by epoch.
    std::thread t([&]{for(int i=0;i<2000;++i){auto e=c.CaptureEpoch();(void)c.Lookup(path,static_cast<uint64_t>(i));(void)c.InsertIfEpoch(path,e,static_cast<uint64_t>(i),5);}});
    for(int i=0;i<100;++i)c.InvalidateAll();t.join();CHECK(c.Lookup(path,1000000000ULL)==false);
    CHECK(!c.Lookup(uint64_t(1),uint64_t(2),uint64_t(0)));
}
void CorruptByte(const std::wstring& p,size_t pos){std::vector<uint8_t>b;if(!ReadAll(p,b)||pos>=b.size())return;b[pos]^=0x80;CHECK(WriteAll(p,b.data(),b.size()));}
void TestBinaryCache(){
    CHECK(hs_gpu_compat::HasProgramBinaryCapability(true,3,3,true,true,true));CHECK(hs_gpu_compat::HasProgramBinaryCapability(false,4,1,true,true,true));CHECK(!hs_gpu_compat::HasProgramBinaryCapability(false,4,0,true,true,true));CHECK(!hs_gpu_compat::HasProgramBinaryCapability(true,4,5,true,false,true));
    using namespace hs_gl_binary; const char abc[]="abc";const Digest abcHash=Sha256::Hash(abc,3);static constexpr uint8_t expectedAbc[32]={0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad};CHECK(std::memcmp(abcHash.data(),expectedAbc,32)==0); const std::wstring root=TempRoot(L"gl"); KeyInput in{};in.stages={{0x8B31,"vertex-original+injected"},{0x8B30,"fragment-injected"}};in.glslVersion="#version 330";in.attributeBindings="0:POSITION;1:TEXCOORD";in.gameVersion="build-1";in.pluginVersion="plugin-1";in.vendor="vendor";in.renderer="renderer";in.glVersion="4.6 vendor driver";in.driverVersion="driver-1";
    const Digest key=MakeKey(in); std::vector<uint8_t> payload={1,3,3,7,9}; ProgramBinaryCache c(root);CHECK(c.Store(key,0x9000,payload.data(),payload.size()));uint32_t format=0;std::vector<uint8_t> got;CHECK(c.TryLoad(key,format,got));CHECK(format==0x9000&&got==payload);CHECK(c.GetState()==State::TryProgramBinary);CHECK(!c.ValidateProgram(false,true));
    std::wstring file=root+L"\\";static constexpr wchar_t hx[]=L"0123456789abcdef";for(auto b:key){file.push_back(hx[b>>4]);file.push_back(hx[b&15]);}file+=L".glb";CHECK(GetFileAttributesW(file.c_str())==INVALID_FILE_ATTRIBUTES);CHECK(c.GetState()==State::SourceFallback);
    CHECK(c.Store(key,0x9000,payload.data(),payload.size()));CHECK(c.TryLoad(key,format,got));CHECK(c.ValidateProgram(true,true));CHECK(c.GetState()==State::Hit);
    CHECK(c.Store(key,0x9000,payload.data(),payload.size()));
    CorruptByte(file,0);CHECK(!c.TryLoad(key,format,got));CHECK(GetFileAttributesW(file.c_str())==INVALID_FILE_ATTRIBUTES);
    CHECK(c.Store(key,0x9000,payload.data(),payload.size()));
    // Truncation and payload bit flip must purge the entry and fail closed.
    CHECK(WriteAll(file, "short", 5));CHECK(!c.TryLoad(key,format,got));
    CHECK(c.Store(key,0x9000,payload.data(),payload.size()));CorruptByte(file,sizeof(RecordHeader));CHECK(!c.TryLoad(key,format,got));
    CHECK(c.Store(key,0x9000,payload.data(),payload.size()));std::vector<uint8_t> raw;CHECK(ReadAll(file,raw));RecordHeader h{};std::memcpy(&h,raw.data(),sizeof(h));h.schema++;std::memcpy(raw.data(),&h,sizeof(h));CHECK(WriteAll(file,raw.data(),raw.size()));CHECK(!c.TryLoad(key,format,got));
    KeyInput upgraded=in;upgraded.driverVersion="driver-2";CHECK(!c.TryLoad(MakeKey(upgraded),format,got));
    CHECK(c.Store(key,0x9000,payload.data(),payload.size()));CHECK(c.TryLoad(key,format,got));CHECK(!c.ValidateProgram(true,false));CHECK(c.GetState()==State::SourceFallback);
    ProgramBinaryCache disabled(root,false);CHECK(!disabled.TryLoad(key,format,got));CHECK(disabled.GetState()==State::Disabled);
    KeyInput empty{};CHECK(!ValidKey(MakeKey(empty)));ProgramBinaryCache cold(TempRoot(L"cold"));CHECK(!cold.TryLoad(key,format,got));CHECK(cold.GetState()==State::SourceFallback);
}
void TestFastJson(){
    char raw[32];for(int i=0;i<32;++i)raw[i]=static_cast<char>(i);fast_json::JsonOutBuf out;CHECK(fast_json::AppendJsonString(out,raw,sizeof(raw),false));
    const std::string encoded(out.data,out.len);for(int i=0;i<32;++i){char needle[7];std::snprintf(needle,sizeof(needle),"\\u00%02X",i);if(i==8||i==9||i==10||i==12||i==13)continue;CHECK(encoded.find(needle)!=std::string::npos);}
    LuaApiTable api{};api.pushlstring=&PushLuaString;const char unicode[]="\"\\u00E9\"";const char* up=unicode;CHECK(fast_json::DecodeString(nullptr,api,up,unicode+sizeof(unicode)-1)==fast_dumper::Status::FallbackNeeded);
    const char* p=out.data;const char* end=out.data+out.len;CHECK(fast_json::DecodeString(nullptr,api,p,end)==fast_dumper::Status::Ok);CHECK(gDecoded.size()==32&&std::memcmp(gDecoded.data(),raw,32)==0);
}
void TestAsyncSave(){
    const std::wstring root=TempRoot(L"save");const std::wstring path=root+L"\\fifo.sav";hc_async_save::AsyncSaveQueue q(1024*1024);const char a[]="first",b[]="second";uint64_t s1=0,s2=0;
    CHECK(q.TryEnqueueEx(path.c_str(),a,sizeof(a),&s1));CHECK(q.TryEnqueueEx(path.c_str(),b,sizeof(b),&s2));CHECK(s1<s2);q.FlushPendingForPath(path.c_str());CHECK(q.WaitForSeq(s1));CHECK(q.WaitForSeq(s2));std::vector<uint8_t> got;CHECK(ReadAll(path,got));CHECK(got.size()==sizeof(b)&&std::memcmp(got.data(),b,sizeof(b))==0);
    q.SetWaitForSingleObjectFnForTest(&FakeTimeout);CHECK(!q.ShutdownAndFlushResult(1));CHECK(q.ShutdownFailed());q.SetWaitForSingleObjectFnForTest(nullptr);CHECK(q.ShutdownAndFlushResult(INFINITE));CHECK(!q.ShutdownFailed());
    hc_async_save::AsyncSaveQueue failed(1024);CHECK(failed.TryEnqueue(path.c_str(),a,sizeof(a)));failed.SetWaitForSingleObjectFnForTest(&FakeFailedWait);CHECK(!failed.ShutdownAndFlushResult(1));CHECK(failed.ShutdownFailed());failed.SetWaitForSingleObjectFnForTest(nullptr);CHECK(failed.ShutdownAndFlushResult(INFINITE));
}
}
int main(){TestFsCache();TestBinaryCache();TestFastJson();TestAsyncSave();if(gFailures){std::cerr<<gFailures<<" checks failed\n";return 1;}std::cout<<"PASS: fs cache PBT + TOCTOU/collision/expiry/capacity; GL binary corruption/fallback; JSON C0 roundtrip; async FIFO/barrier/shutdown\n";return 0;}
