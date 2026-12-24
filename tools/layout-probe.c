#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <winioctl.h>
#include <stdio.h>
#include <stdint.h>
static void run(wchar_t drive) {
    wchar_t path[] = L"\\\\.\\C:";
    path[4]=drive;
    HANDLE h=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE,NULL,OPEN_EXISTING,0,NULL);
    DWORD got;
    NTFS_VOLUME_DATA_BUFFER info;
    if(!DeviceIoControl(h,FSCTL_GET_NTFS_VOLUME_DATA,NULL,0,&info,sizeof(info),&got,NULL)){printf("volume error %lu\n",GetLastError());return;}
    printf("volume %c MFT=%lld record=%lu cluster=%lu\n",drive,info.MftValidDataLength.QuadPart,info.BytesPerFileRecordSegment,info.BytesPerCluster);
    QUERY_FILE_LAYOUT_INPUT q={0};
    q.Flags=QUERY_FILE_LAYOUT_RESTART|QUERY_FILE_LAYOUT_INCLUDE_NAMES|QUERY_FILE_LAYOUT_INCLUDE_STREAMS|QUERY_FILE_LAYOUT_INCLUDE_STREAMS_WITH_NO_CLUSTERS_ALLOCATED;
    const DWORD cap=4*1024*1024;
    char *buf=malloc(cap);
    unsigned long long start=GetTickCount64(), total=0,bytes=0,names=0;
    for(;;) {
        if (!DeviceIoControl(h,FSCTL_QUERY_FILE_LAYOUT,&q,sizeof(q),buf,cap,&got,NULL)) {
            printf("layout end %lu elapsed %llums records %llu names %llu bytes %llu\n",GetLastError(),GetTickCount64()-start,total,names,bytes);break;
        }
        q.Flags&=~QUERY_FILE_LAYOUT_RESTART;
        QUERY_FILE_LAYOUT_OUTPUT *r=(void*)buf;
        if(!total)printf("layout bytes %lu files %lu flags %lu after %llums\n",got,r->FileEntryCount,r->Flags,GetTickCount64()-start);
        if(!r->FileEntryCount||GetTickCount64()-start>110000)break;
        total+=r->FileEntryCount;
        bytes+=got;
        for(FILE_LAYOUT_ENTRY *f=(void*)(buf+r->FirstFileOffset);;) {
            for(DWORD off=f->FirstNameOffset;off;){
                FILE_LAYOUT_NAME_ENTRY *n=(void*)((char*)f+off);names++;
                if(drive=='D' && n->FileNameLength>=34 && !wcsncmp(n->FileName,L"blooddisk-layout-",17)) {
                    printf("layout %.*ls id=%llx parent=%llx flags=%lu attr=%lx\n",n->FileNameLength/2,n->FileName,f->FileReferenceNumber,n->ParentFileReferenceNumber,n->Flags,f->FileAttributes);
                    for(DWORD at=f->FirstStreamOffset;at;){
                        STREAM_LAYOUT_ENTRY *s=(void*)((char*)f+at);
                        printf("layout stream %lx (%.*ls) length=%lu EOF=%lld size=%lld flags=%lx\n",s->AttributeTypeCode,s->StreamIdentifierLength/2,s->StreamIdentifier,s->StreamIdentifierLength,s->EndOfFile.QuadPart,s->AllocationSize.QuadPart,s->Flags);
                        if(!s->NextStreamOffset)break;
                        at+=s->NextStreamOffset;
                    }
                }
                if (!n->NextNameOffset)break;
                off+=n->NextNameOffset;
            }
            if(!f->NextFileOffset)break;
            f=(void*)((char*)f+f->NextFileOffset);
        }
    }
    free(buf);
    CloseHandle(h);
}
int main(void){run('D');run('C');run('C');return 0;}
