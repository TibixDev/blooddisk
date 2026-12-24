#include <stdio.h>
static void check_record(unsigned char *r);
#include "../app/mft.c"

typedef struct { DWORD tag; uint64_t count, disk, named, logical, physical; } Totals;
static Totals tags[128];
static unsigned ids;
static void check_record(uint8_t *r) {
    if(nt32(r)!=0x454c4946 || !(nt16(r+22)&1))return;
    if(nt32(r+44)<16 || !nt16(r+20))return;
    DWORD tag=0, flags=0;
    uint64_t disk=0,named=0,physical=0,logical=0;
    for(unsigned pos=nt16(r+20);pos+24<=nt32(r+24);){
        uint8_t *a=r+pos;
        unsigned type=nt32(a),len=nt32(a+4);
        if(type==UINT32_MAX||!len)return;
        pos+=len;
        if(type==0xc0 && !a[8])tag=nt32(a+nt16(a+20));
        if(type==0x10 && !a[8])flags=nt32(a+nt16(a+20)+32);
        if(type==0x30 && !a[8]) {
            uint8_t *v=a+nt16(a+20);
            uint64_t parent=nt64(v)&NTFS_INDEX_MASK;
            if(parent<128 && parent!=5 && nt32(r+44)<128 && !nt64(r+32))printf("layout record=%u parent=%llu flags=%x ns=%u\n",nt32(r+44),parent,flags,v[65]);
        }
        if(type==0x80 && a[8] && !nt64(a+16)) {
            if(a[9])named+=nt64(a+40);
            else {disk+=nt64(a+40);logical+=nt64(a+48);physical+=nt16(a+32)>=72?nt64(a+64):nt64(a+40);}
        }
    }
    if(tag || (flags&0x400)){
        unsigned i=0;
        for(;i<ids&&tags[i].tag!=tag;i++);
        if(i==128)return;
        if(i==ids)ids++;
        tags[i].tag=tag;tags[i].count++;tags[i].logical+=logical;tags[i].disk+=disk;tags[i].named+=named;tags[i].physical+=physical;
    }
}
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
        if(BLOCK_BYTES==2097152) {
            MftReader *m=(MftReader*)(uintptr_t)info.handle;
            (void)m;
        }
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
int main(void) {
    printf("layout block %d depth %d\n",BLOCK_BYTES,QUEUE_DEPTH);
    test('C');
    for(unsigned i=0;i<ids;i++)printf("layout tag=0x%08lx count=%llu logical=%llu disk=%llu physical=%llu named=%llu\n",tags[i].tag,tags[i].count,tags[i].logical,tags[i].disk,tags[i].physical,tags[i].named);
    return 0;
}
