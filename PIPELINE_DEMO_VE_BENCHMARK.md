# Pipeline Demo ve Performans Karşılaştırması

Bu belge iki amaç için hazırlanmıştır:

1. Beş aşamalı pipeline'ın forwarding, load-use stall, yapısal bellek stall'ı, branch/JAL flush ve çok çevrimli MDU stall davranışlarını kısa bir RV32IM programıyla göstermek.
2. Samet Alper Özdemir'in multi-cycle işlemcisinde kullandığı benchmark'ın aynısını çalıştırarak iki tasarımı eşit koşullarda karşılaştırmak.

> Not: Bu tasarımda branch predictor yoktur. Branch akışı static not-taken yaklaşımıyla sürer; alınan branch, JAL veya JALR EX aşamasında çözüldüğünde iki genç komut flush edilir.

## 1. Pipeline özelliklerini gösteren RV32IM programı

```asm
.section .text
.globl main

main:
    lui   x20, 0x20000        # x20 = 0x20000000, DMEM başlangıcı

    addi  x5,  x0, 5         # P1: x5 = 5
    addi  x6,  x0, 10        # P2: x6 = 10

    add   x7,  x5, x6        # P3: x7 = 15
                              # EX/MEM ve MEM/WB forwarding

    add   x8,  x7, x5        # P4: x8 = 20
                              # x7 için EX/MEM forwarding

    sw    x8,  0(x20)        # P5: DMEM[0] = 20
                              # Store-data forwarding

    lw    x9,  0(x20)        # P6: x9 = 20
                              # Önceki store ile bellek portu çakışması

    add   x10, x9, x0        # P7: x10 = 20
                              # Load-use: bubble/stall gerekir

    beq   x10, x8, taken     # P8: koşul doğru, branch alınır
                              # Arkadaki P9 ve P10 flush edilir

    addi  x11, x0, 99        # P9: YANLIŞ YOL, çalışmamalı
    sw    x11, 4(x20)        # P10: YANLIŞ YOL, belleğe yazmamalı

taken:
    mul   x12, x5, x6        # P11: x12 = 50
                              # MDU bitene kadar pipeline stall

    div   x13, x6, x5        # P12: x13 = 2
                              # 32 iterasyonlu division stall

    add   x14, x12, x13      # P13: x14 = 52

    jal   x15, done          # P14: jump; iki genç komut flush

    addi  x16, x0, 77        # P15: YANLIŞ YOL, çalışmamalı
    sw    x16, 8(x20)        # P16: YANLIŞ YOL, belleğe yazmamalı

done:
    sw    x14, 12(x20)       # P17: DMEM[3] = 52

halt:
    jal   x0, halt
```

## 2. Beklenen sonuçlar

| Konum | Beklenen değer | Doğruladığı özellik |
|---|---:|---|
| `x7` | 15 | İki farklı forwarding kaynağı |
| `x8` | 20 | Arka arkaya EX/MEM forwarding |
| `x9` | 20 | Load işlemi |
| `x10` | 20 | Load-use stall sonrası doğru operand |
| `x11` | 0 | Branch arkasındaki yanlış komut flush edildi |
| `x12` | 50 | MUL ve MDU stall |
| `x13` | 2 | DIV ve uzun MDU stall |
| `x14` | 52 | MDU sonuçlarının sonraki komutta kullanılması |
| `x16` | 0 | JAL arkasındaki yanlış komut flush edildi |
| `DMEM[0]` | 20 | Store/load ve tek bellek portu kontrolü |
| `DMEM[1]` | 0 | Branch arkasındaki store iptal edildi |
| `DMEM[2]` | 0 | JAL arkasındaki store iptal edildi |
| `DMEM[3]` | 52 | Programın nihai sonucu |

## 3. Forwarding'in kağıt üzerinde gösterimi

İlgili komutlar:

```asm
P1: addi x5, x0, 5
P2: addi x6, x0, 10
P3: add  x7, x5, x6
P4: add  x8, x7, x5
```

| Komut | C1 | C2 | C3 | C4 | C5 | C6 | C7 |
|---|---|---|---|---|---|---|---|
| P1 | IF | ID | EX | MEM | WB |  |  |
| P2 |  | IF | ID | EX | MEM | WB |  |
| P3 |  |  | IF | ID | EX | MEM | WB |
| P4 |  |  |  | IF | ID | EX | MEM |

C5'te P3 EX aşamasındadır:

- `x5`, P1'in MEM/WB yolundan gelir.
- `x6`, P2'nin EX/MEM yolundan gelir.
- P3 register file'a yazılmayı beklemeden `x7=15` hesaplar.

C6'da P4, `x7` değerini P3'ün EX/MEM çıkışından alır.

## 4. Load-use stall'ın kağıt üzerinde gösterimi

İlgili komutlar:

```asm
P6: lw  x9, 0(x20)
P7: add x10, x9, x0
P8: beq x10, x8, taken
```

| Komut | C1 | C2 | C3 | C4 | C5 | C6 |
|---|---|---|---|---|---|---|
| P6 `lw` | IF | ID | EX | MEM | WB |  |
| P7 `add` |  | IF | ID | STALL | EX | MEM |
| P8 `beq` |  |  | IF | STALL | ID | EX |
| Bubble |  |  |  | EX | MEM | WB |

`LW` verisi EX sonunda hazır olmadığı için normal ALU forwarding'i yeterli değildir. Stall çevriminde:

- PC tutulur.
- IF/ID tutulur.
- ID/EX'e bubble gönderilir.
- Load verisi hazır olduğunda P7 EX aşamasına ilerler.

P5 store ile P6 load aynı tek portlu belleği çakışan çevrimde kullanmak isterse store commit'e öncelik verilir ve load bir çevrim bekletilir.

## 5. Branch flush'ın kağıt üzerinde gösterimi

P8 EX aşamasında alınmış olarak çözülürken pipeline durumu:

```text
EX : P8  beq             -> branch taken
ID : P9  addi x11,99     -> FLUSH
IF : P10 sw x11,4(x20)   -> FLUSH
PC : taken adresi
```

Branch predictor kullanılmaz. Sequential fetch static not-taken kabulüyle sürer. Branch alınırsa yanlış yoldaki iki genç komut temizlenir. Bu nedenle `x11=0` ve `DMEM[1]=0` kalmalıdır.

## 6. JAL flush'ın gösterimi

P14 EX aşamasına geldiğinde:

```text
EX : P14 jal x15,done    -> hedef adres seçilir
ID : P15 addi x16,77     -> FLUSH
IF : P16 sw x16,8(x20)   -> FLUSH
PC : done adresi
```

Bu nedenle `x16=0` ve `DMEM[2]=0` kalmalıdır.

## 7. MDU stall'ın gösterimi

`MUL` veya `DIV` EX aşamasına geldiğinde genel akış:

```text
MDU start
    |
    v
MDU busy = 1
    |
    +--> PC, IF/ID ve ID/EX tutulur
    +--> Aynı MDU komutu EX aşamasında kalır
    |
    v
MDU done = 1
    |
    v
Sonuç EX/MEM'e aktarılır ve pipeline devam eder
```

MUL kısa bir bekleme oluşturur. DIV, 32 restoring-division iterasyonu nedeniyle daha uzun süre pipeline'ı tutar.

## 8. Waveform'da izlenecek sinyaller

- `imem_addr` veya PC
- IF/ID instruction ve valid
- ID/EX instruction ve valid
- EX/MEM valid ve sonuç
- MEM/WB valid ve write-back sonucu
- `pc_stall`
- Pipeline flush sinyalleri
- Forwarding seçim sinyalleri
- `ex_mdu_start`
- `ex_mdu_busy`
- `ex_mdu_done`
- `dmem_read_en`
- `dmem_write_en`
- `dmem_byte_enable`
- Register-file write enable, `rd` ve write data

Waveform üzerinde özellikle şu anlar işaretlenmelidir:

1. P3 ve P4 için forwarding seçimleri.
2. P6-P7 arasındaki load-use stall ve bubble.
3. P8 alındığında P9-P10'un flush edilmesi.
4. P11/P12 çalışırken PC'nin sabit kalması.
5. P14 sonrasında P15-P16'nın flush edilmesi.
6. Yanlış yoldaki store'ların `dmem_write_en` üretmemesi.

## 9. Samet Alper benchmark karşılaştırması

Samet Alper Özdemir'in raporundaki `benchmark.c`, 1000 iterasyon boyunca aşağıdaki karışık iş yükünü çalıştırır:

```c
for (k = 1; k <= 1000; k++) {
    a = (unsigned int)k;
    b = (unsigned int)(k + 1);

    acc += a + b;            // add
    acc += a * b;            // mul
    if (b != 0)
        acc += a / b;        // divu
    if (acc & 1u)
        acc ^= 0xDEADu;      // branch
}
```

Pipeline ölçümü için `make sim_benchmark` çalıştırıldı. 1.000 iterasyon sonunda
sağlama değeri `0x1405C478` oldu. Karşılaştırma için kaynakçada belirtilen
rapordaki sonuçlar kullanıldı. Pipeline sürümü dört komut daha yürüttü.
100 MHz değerleri simülasyon sonuçlarından hesaplanmıştır.

### Ölçüm sonuçları

| Ölçüm | Samet Alper multi-cycle | Bizim 5-stage pipeline |
|---|---:|---:|
| Retired instruction | 39.030 | 39.034 |
| Çevrim | 206.124 | **96.048** |
| CPI | 5,28 | **2,46** |
| 100 MHz MIPS | 18,9 | **40,6** |
| Göreli hız | 1x | **2,15x** |

Çevrim azalması:

```text
(206124 - 96048) / 206124 * 100 = %53,4
```

Hızlanma:

```text
206124 / 96048 = 2,15x
```

### Sunumda kullanılabilecek açıklama

> Aynı makine kodu ve aynı 39.030 retired instruction için multi-cycle işlemci 206.124 çevrim, beş aşamalı pipeline işlemcimiz 96.048 çevrim harcamıştır. Pipeline tasarımı toplam çevrim sayısını %53,4 azaltmış ve yaklaşık 2,15 kat hızlanma sağlamıştır.

Pipeline CPI değerinin 1'e yaklaşmamasının temel nedeni benchmark'ın her iterasyonda bir `DIVU` çalıştırmasıdır. Division birimi 32 iterasyonlu ve çok çevrimlidir; çalışırken pipeline tutulur. Buna rağmen ALU, branch ve diğer komutların üst üste yürütülmesi toplam çevrim sayısını önemli ölçüde azaltır.

Simülasyon testbench'inin bildirdiği toplam 142.433 çevrim UART mesajlarının gönderilmesini de içerir. Performans karşılaştırmasında kullanılacak doğru değer, `cycle` ve `instret` CSR'larıyla yalnız benchmark bölgesi için ölçülen **96.048 çevrimdir**.

## 10. Sunum sırası

1. Beş pipeline aşamasını gösterin: IF, ID, EX, MEM, WB.
2. P1-P4 ile forwarding tablosunu anlatın.
3. P6-P7 ile load-use stall ve bubble'ı gösterin.
4. P8-P10 ile alınan branch ve iki genç komutun flush edilmesini gösterin.
5. P11-P12 ile MDU busy süresince pipeline'ın tutulmasını gösterin.
6. P14-P16 ile JAL flush davranışını gösterin.
7. Register ve bellek sonuçlarıyla yanlış yol komutlarının yan etki üretmediğini kanıtlayın.
8. Son olarak aynı benchmark'ın multi-cycle ve pipeline sonuçlarını karşılaştırın.

## 11. Kaynaklar

- Samet Alper Özdemir proje raporu: multi-cycle benchmark sonucu ve CPI ölçümü.
- `sw/tests/benchmark.c`: pipeline işlemcide çalıştırılan aynı benchmark kaynağı.
- `tb/integration/tb_benchmark.sv`: benchmark'ın tamamlandığını ve UART `Done` çıktısını doğrulayan testbench.
- Pipeline mikro testleri: `tb_pipeline_forwarding.sv`, `tb_load_use.sv`, `tb_pipeline_mdu.sv` ve `tb_cpu_regression.sv`.

## 12. FPGA switch/LED demosunu derleme ve yükleme

Kartta kullanılan gerçek demo kaynağı `sw/tests/pipeline_demo.S` dosyasıdır.

Derleme:

```bash
make compile_pipeline_demo
```

Bu hedef iki dosya üretir:

```text
sw/tests/pipeline_demo.elf
sw/tests/pipeline_demo.bin
```

Bootloader'ı UART moduna zorlamak için BTNC basılıyken CPU reset uygulanır. Kart `BOOT` mesajını gönderdikten sonra:

```bash
python3 scripts/uart_upload.py \
  /dev/cu.usbserial-XXXX \
  sw/tests/pipeline_demo.bin
```

Yükleme tamamlandığında kart `SAVE` ve `OK` mesajlarını gönderir, ardından program `0x00000000` adresinden çalışmaya başlar. SW[2:0] değiştirilerek ilgili sonuç LED'lerde seçilir.
