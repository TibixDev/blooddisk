#include <stdio.h>
#include "../app/mft.c"

static void test(char drive) {
    char root[]="C:\\";
    root[0]=drive;
    HANDLE h=CreateFileA(root,FILE_READ_ATTRIBUTES,7,NULL,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS,NULL);
    BY_HANDLE_FILE_INFORMATION stat;
    if(!GetFileInformationByHandle(h,&stat)) return;
    CloseHandle(h);
    uint64_t id=((uint64_t)stat.nFileIndexHigh<<32)|stat.nFileIndexLow;
    NtfsRow *rows=calloc(32768,sizeof(*rows));
    uint8_t *names=malloc(4*1024*1024);
    MftInfo info={0};
    uint64_t start=GetTickCount64();
    int status=bd_win_mft_open(root,3,stat.dwVolumeSerialNumber,id,&info);
    printf("volume %c open=%d records=%llu root=%llx\n",drive,status,info.records,id);
    if(status) {
        char file[]="\\\\?\\C:\\$MFT::$DATA";file[4]=drive;
        HANDLE table=CreateFileA(file,FILE_READ_ATTRIBUTES,7,NULL,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS,NULL);
        printf("table open %d error %lu\n",table!=INVALID_HANDLE_VALUE,GetLastError());
        int valid=GetFileInformationByHandle(table,&stat);
        printf("table info %d error %lu\n",valid,GetLastError());
        CloseHandle(table);
        free(rows);free(names);return;
    }
    uint64_t count=0,n=0,bytes=0,ext=0;
    while ((status=bd_win_mft_next(&info,rows,32768,names,4*1024*1024))>0) {
        if(status==2)continue;
        count+=info.rows;bytes+=info.bytes;
        for(uint64_t j=0;j<info.rows;j++){
            NtfsRow *r=rows+j;
            n+=r->length>0;ext+=!(r->flags&NTFS_BASE);
            if(drive=='D' && r->length>=17 && !memcmp(names+r->offset,"blooddisk-layout-",17))
                printf("fixture %.*s disk=%llu size=%llu flags=%x\n",r->length,names+r->offset,r->disk,r->size,r->flags);
        }
    }
    printf("RESULT status=%d cursor=%llu rows=%llu names=%llu ext=%llu bytes=%llu elapsed=%llums\n",status,info.cursor,count,n,ext,bytes,GetTickCount64()-start);
    if(status==-ERROR_INVALID_DATA) {
        MftReader *m=(MftReader*)(uintptr_t)info.handle;
        Block *b=&m->blocks[m->next];
        uint8_t *r=b->buffer+(info.cursor-b->index)*m->record;
        printf("record number=%u flags=%x usa=%u words=%u attr=%u used=%u alloc=%u\n",nt32(r+44),nt16(r+22),nt16(r+4),nt16(r+6),nt16(r+20),nt32(r+24),nt32(r+28));
    }
    bd_win_mft_close(info.handle);
    free(rows);free(names);
}
int main(void){test('D');test('C');test('C');return 0;}
