#!/usr/bin/env Rscript
# _*_ coding:utf-8 _*_
#
# @Version : 1.0
# @Project : https://github.com/shueho/BioDataTools
# @Time    : 2026/1/23 18:15
# @Author  : Hao Xue
# @E-mail  : studid@163.com
# @File    : RSCUPlot2.R
#
# Analyze the codon usage bias of protein-coding genes and generate a bar chart of Relative Synonymous Codon Usage (RSCU). 

packages <- c("seqinr", "ggplot2", "aplot", "dplyr", "tidyr")

cran_mirror <- "https://mirrors.tuna.tsinghua.edu.cn/CRAN/"
for (pkg in packages) {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    cat("Installing package:", pkg, "\n")
    install.packages(pkg, dependencies = TRUE, repos = cran_mirror)
  }
}
invisible(lapply(packages, require, character.only = TRUE))

# pcg = "pcgs.fa"
# codonTable = 2
# gene = "Total"

library(seqinr)
library(ggplot2)
library(aplot)
library(dplyr)
library(tidyr)

plot_rscu = function(rscu_d, out_path,h1=0.6,h2=12,yLim=6.2){
  colnames(rscu_d) = c("V1","V2","V3","V4")
  p1<-ggplot(rscu_d,
             aes(fill=as.character(V4),x=V2,y=V3))+
    geom_bar(position = "stack",
             stat="identity")+
    theme_bw()+
    scale_y_continuous(expand=c(0,0),
                       limits = c(0,yLim))+
    labs(y="RSCU",
         x="")+
    theme_classic()+
    theme(legend.position = "none",
          axis.text = element_text(family = "serif",size = 20),
          axis.title.y = element_text(family = "serif",size = 20),
          axis.text.x = element_text(margin = margin(t = 8)),
          axis.text.y = element_text(margin = margin(r = 8))
    )
  p2<-ggplot(rscu_d,
             aes(x=V2,y=V4))+
    geom_label(aes(label=V1,fill=as.character(V4)),
               size=5.5,
               family = "serif")+
    labs(x="",y="")+
    ylim(-8,10)+
    theme_minimal()+
    theme(legend.position = "none",
          axis.text = element_blank(),
          axis.ticks = element_blank(),
          panel.grid = element_blank())

  p=insert_bottom(p1,p2,height = h1)
  ggsave(p,filename= out_path,width = 15,height = h2)
  #Saving 5.99 x 4.42 in image
}
main_fun = function(pcg,codonTable,gene="Total"){
  # 01.读取fasta文件，得到PCGs的CDS序列
  extract_first_three <- function(strings) {
    substr(strings, 1, 3)
  }
  extract_last_chars <- function(strings) {
    len <- nchar(strings)
    remainder <- len %% 3
    start_pos <- len - (ifelse(remainder == 0, 2, remainder - 1))
    substr(strings, start_pos, len)
  }
  read_fasta_to_df <- function(fasta_file) {
    sequences <- read.fasta(fasta_file, as.string = TRUE)
    # 序列名称不可重复，否则后面按名称展开成矩阵会串行
    if (anyDuplicated(names(sequences))) {
      dup_names <- unique(names(sequences)[duplicated(names(sequences))])
      stop(paste0("序列名称重复：", paste(dup_names, collapse = "、"),
                  "。请修改 FASTA 标题后重试（第一个空格前的内容作为序列名称）。"))
    }
    result_df <- data.frame(
      GENE = names(sequences),
      SEQ = as.character(gsub("T", "U", toupper(sequences))),
      LEN = nchar(as.character(sequences)),
      stringsAsFactors = FALSE
    )
    result_df$STA = extract_first_three(result_df$SEQ)
    result_df$TER = extract_last_chars(result_df$SEQ)
    return(result_df)
  }
  fasta_df <- read_fasta_to_df(pcg)
  write.csv(fasta_df, file = "01-sequences.csv", row.names = FALSE)
  
  # 02.获得所有PCGs的密码子使用情况
  #    序列先清洗：只保留 IUPAC 核酸字符（含简并/未知/稀有碱基），其余字符（gap、数字、星号等）剔除
  #    含非 ACGU 的密码子整码跳过，不参与统计；清洗、跳过、尾部余碱基都记到 08-sequence_check.csv
  calculate_gene_codon_frequency <- function(gene_data) {
    gene_name_col <- colnames(gene_data)[1]
    sequence_col <- colnames(gene_data)[2]
    result_list <- list()
    check_list <- list()
    for (i in 1:nrow(gene_data)) {
      gene_name <- as.character(gene_data[[gene_name_col]][i])
      raw_seq <- as.character(gene_data[[sequence_col]][i])
      len_raw <- nchar(raw_seq)
      seq <- gsub("[^ACGURYSWKMBDHVNX]", "", raw_seq)
      len <- nchar(seq)
      full_length <- len - (len %% 3)
      codons_all <- unlist(strsplit(substr(seq, 1,full_length), "(?<=.{3})", perl = TRUE))
      if (is.null(codons_all)) codons_all <- character(0)
      bad_codons <- codons_all[grepl("[^ACGU]", codons_all)]
      codons <- codons_all[!grepl("[^ACGU]", codons_all)]
      codon_count <- table(codons)
      total_codons <- sum(codon_count)
      codon_freq <- codon_count / total_codons
      if (total_codons > 0) {
        gene_freq <- data.frame(
          gene_name = gene_name,
          #codon = names(codon_freq),
          count = codon_count,
          frequency = as.numeric(codon_freq),
          stringsAsFactors = FALSE
        )
        result_list[[i]] <- gene_freq
      }
      bad_tab <- table(bad_codons)
      check_list[[i]] <- data.frame(
        GENE = gene_name,
        LEN_RAW = len_raw,
        LEN_CLEAN = len,
        REMOVED_CHARS = len_raw - len,
        REMOVED_DETAIL = paste(unique(unlist(strsplit(gsub("[ACGURYSWKMBDHVNX]", "", raw_seq), ""))), collapse = ""),
        TAIL_BASES = substr(seq, full_length + 1, len),
        TAIL_LEN = len - full_length,
        CODONS_USED = as.integer(total_codons),
        CODONS_SKIPPED = length(bad_codons),
        SKIPPED_DETAIL = if (length(bad_codons) == 0) "" else paste(paste0(names(bad_tab), "(", as.integer(bad_tab), ")"), collapse = ";"),
        stringsAsFactors = FALSE
      )
    }
    result <- do.call(rbind, result_list)
    rownames(result) <- NULL
    seq_check <- do.call(rbind, check_list)
    rownames(seq_check) <- NULL
    return(list(codon_freq = result, seq_check = seq_check))
  }
  freq_result <- calculate_gene_codon_frequency(fasta_df)
  codon_freq <- freq_result$codon_freq
  # 一条有效密码子都没有时（全 N / 全 gap / 全是碎片），03-07 的矩阵与图无从谈起：
  # 02 仍写出只含表头的空表（避免 0 字节文件打不开），随后跳过 03-07 并说明原因，
  # 而不是让 spread(NULL) 抛出一句用户看不懂的报错
  if (is.null(codon_freq) || nrow(codon_freq) == 0) {
    codon_freq <- data.frame(gene_name = character(0), count.codons = character(0),
                             count.Freq = integer(0), frequency = numeric(0))
    empty_input <- TRUE
  } else {
    empty_input <- FALSE
  }
  write.csv(codon_freq, file = "02-Codon_occurrence_in_all_gene.csv", row.names = FALSE)
  write.csv(freq_result$seq_check, file = "08-sequence_check.csv", row.names = FALSE)
  if (empty_input) {
    message("没有任何基因含有效密码子，已跳过 03-07 的 RSCU 计算；逐条明细见 08 文件")
    return(invisible(NULL))
  }
  
  # 03.获得所有PCGs，以及整体的密码子使用情况
  generate_codon_list <- function() {
    bases <- c("U", "C", "A", "G")
    codons <- character()
    
    # 三重循环生成所有密码子组合
    for (i in 1:length(bases)) {
      for (j in 1:length(bases)) {
        for (k in 1:length(bases)) {
          codon <- paste(bases[j], bases[i], bases[k], sep = "")
          codons <- c(codons, codon)
        }
      }
    }
    
    # 返回标准顺序的密码子列表
    return(codons)
  }
  getCodonList = function(con_num){
    codon_list <- generate_codon_list()
    dic = data.frame(codon=codon_list)
    dic$A = translate(unlist(strsplit(gsub("U","T",dic$codon), "")),numcode = con_num)
    dic$AAA = aaa(dic$A)
    return(dic)
  }
  getCoutMatrix = function(con_num){
    #con_num = 2
    co_matrix = t(spread(codon_freq[c(1,2,3)], key = count.codons, value = count.Freq))
    new_colnames <- as.character(co_matrix[1,])
    co_matrix = data.frame(codon = rownames(co_matrix[-1, , drop = FALSE]), co_matrix[-1, , drop = FALSE])
    colnames(co_matrix) = c("codon",new_colnames)
    tem = data.frame(codon=generate_codon_list())
    co_matrix = merge(tem, co_matrix, by = "codon",all=TRUE)
    co_matrix[is.na(co_matrix)] <- 0
    co_matrix[, -1] <- lapply(co_matrix[, -1, drop = FALSE], as.numeric) 
    co_matrix$Total <- rowSums(co_matrix[, -1, drop = FALSE])
    co_matrix = merge(getCodonList(con_num), co_matrix, by = "codon",all=TRUE)
    co_matrix$codon = factor(co_matrix$codon,levels = generate_codon_list())
    co_matrix = co_matrix[order(co_matrix$codon),]
    return(co_matrix)
  }
  coMatrix = getCoutMatrix(codonTable)
  write.csv(coMatrix, file = "03-Codon_occurrence_matrix.csv", row.names = FALSE)
  
  # 04.获取RSCU矩阵
  RSCUMatrix <- coMatrix %>%
    group_by(AAA) %>%
    mutate(
      across(
        .cols = -c(1,2),
        .fns = list(
          result = ~ .x / sum(.x) * n()
        )
      )
    ) %>%
    ungroup()
  write.csv(RSCUMatrix, file = "04-RSCU_matrix.csv", row.names = FALSE)
  
  # 05.指定基因的密码子使用情况
  gene_RSCU = data.frame(RSCUMatrix[c("codon","A","AAA",gene,paste(gene,"_result",sep=""))])
  write.csv(gene_RSCU, file = paste("05-",gene,"_RSCU.csv",sep=""), row.names = FALSE)
  
  # 06.导出绘图数据模板
  df = gene_RSCU[c(1,3,5)]
  df <- df[df$AAA != "Stp", ]
  df$flag <- NA
  aaa_counter <- list()
  for (i in 1:nrow(df)) {
    if (!df$AAA[i] %in% names(aaa_counter)) {
      # 首次出现，初始化计数器为1
      aaa_counter[[df$AAA[i]]] <- 8
      df$flag[i] <- aaa_counter[[df$AAA[i]]]  # 初始flag为8
    } else {
      aaa_counter[[df$AAA[i]]] = aaa_counter[[df$AAA[i]]] - 2
      df$flag[i] <- aaa_counter[[df$AAA[i]]]
    }
  }
  
  df <- df %>%
    group_by(AAA) %>%
    mutate(
      row_num = row_number(),
      AAA = AAA #ifelse(n() > 4 & row_num <= 4, paste0(AAA, "1"),
                   #ifelse(n() > 4 & row_num > 4, paste0(AAA, "2"), AAA))
    ) %>%
    ungroup() %>%
    select(-row_num)
  write.csv(df, file = paste("06-",gene,"_RSCU_plot_file.csv",sep=""), row.names = FALSE)
  
  # 07.默认参数绘制RSCU图
  plot_rscu(df,paste("07-",gene,"_RSCU_plot.pdf",sep=""),yLim = ifelse(codonTable == 5, 8, 6.2))
  return(df)
}
print("示例：df = main_fun(pcg,codonTable)")


#df<-read.csv('rscu.txt',header=F,stringsAsFactors = F,sep = "\t")
#plot_rscu(df,"111.pdf",0.1,24,8.2)

