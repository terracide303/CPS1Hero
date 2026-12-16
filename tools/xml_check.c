// SPDX-License-Identifier: GPL-3.0-or-later
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include "config.h"
#include "xml.h"
#include "puff.h"
static unsigned char *src; static int pos;
static unsigned char getb(void){return src[pos++];}
int main(int argc,char**argv){
  src=malloc(65536); memset(src,0,65536); int n=0,v; FILE*f=fopen(argv[1],"r");
  while(fscanf(f,"%x",&v)==1) src[n++]=v;
  printf("hex bytes %d first %02x\n",n,src[0]);
  pos=10; unsigned long dl=0,sl=65536;
  if(src[3]!=0){printf("flags %d\n",src[3]);}
  int r=puff(NULL,&dl,getb,&sl); printf("puff1 ret %d len %lu\n",r,dl);
  unsigned char*dst=malloc(dl+1); pos=10; sl=65536; r=puff(dst,&dl,getb,&sl); dst[dl]=0; printf("puff2 ret %d\n",r);
  config_init(); for(unsigned long i=0;i<dl;i++) if(xml_parse(dst[i])<0){printf("xml parse error at %lu\n",i);break;}
  config_dump();
  // root summary
  int k=0; for(config_menu_entry_t*e=cfg->menu->entries;e;e=e->next){k++;
    const char*l = e->type==1?e->menu->label: e->type==4?e->button->label: e->type==5?e->image->label:"?";
    printf("root %d: %s %s",k,config_menuentry_get_type_str(e),l);
    if(e->type==4) printf(" action=%s", e->button->action?e->button->action->name:"-");
    printf("\n");}
  return 0;}
