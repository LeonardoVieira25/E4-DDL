SET client_min_messages = warning;
DROP TABLE IF EXISTS exame_solicitado, tipo_exame, item_receita, receita,
    atendimento, consulta_convenio, consulta, carteirinha, convenio,
    paciente_responsavel, responsavel_legal, paciente, cep, bloqueio_consultorio,
    bloqueio_medico, escala_expediente, consultorio, medico_especialidade,
    especialidade, administrador, recepcionista, medico, usuario CASCADE;

CREATE EXTENSION IF NOT EXISTS btree_gist;
RESET client_min_messages;

-- =====================================================================
-- USUÁRIOS (generalização total e exclusiva: uma tabela por classe)
-- =====================================================================

CREATE TABLE usuario (
    id_usuario   SERIAL       NOT NULL,
    nome         VARCHAR(100) NOT NULL,
    login        VARCHAR(40)  NOT NULL,
    senha_hash   VARCHAR(255) NOT NULL,
    email        VARCHAR(120) NOT NULL,
    perfil       VARCHAR(15)  NOT NULL,
    ativo        BOOLEAN      NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_usuario PRIMARY KEY (id_usuario),
    CONSTRAINT uq_usuario_login UNIQUE (login),
    CONSTRAINT uq_usuario_email UNIQUE (email),
    -- alvo da FK composta das subclasses (garante a exclusividade)
    CONSTRAINT uq_usuario_id_perfil UNIQUE (id_usuario, perfil),
    CONSTRAINT ck_usuario_perfil CHECK (perfil IN ('MEDICO', 'RECEPCIONISTA', 'ADMINISTRADOR')),
    CONSTRAINT ck_usuario_email CHECK (email LIKE '_%@_%._%'),
    CONSTRAINT ck_usuario_nome CHECK (btrim(nome) <> ''),
    CONSTRAINT ck_usuario_login CHECK (login ~ '^[a-z0-9._]{3,40}$')
);

CREATE TABLE medico (
    id_usuario   INTEGER      NOT NULL,
    perfil       VARCHAR(15)  NOT NULL DEFAULT 'MEDICO',
    crm          VARCHAR(10)  NOT NULL,
    uf_crm       CHAR(2)      NOT NULL,
    telefone     VARCHAR(20)  NOT NULL,
    CONSTRAINT pk_medico PRIMARY KEY (id_usuario),
    CONSTRAINT fk_medico_usuario FOREIGN KEY (id_usuario, perfil)
        REFERENCES usuario (id_usuario, perfil) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT uq_medico_crm UNIQUE (crm, uf_crm),
    CONSTRAINT ck_medico_perfil CHECK (perfil = 'MEDICO'),
    CONSTRAINT ck_medico_crm CHECK (crm ~ '^[0-9]{4,10}$'),
    CONSTRAINT ck_medico_uf CHECK (uf_crm ~ '^[A-Z]{2}$')
);

CREATE TABLE recepcionista (
    id_usuario   INTEGER      NOT NULL,
    perfil       VARCHAR(15)  NOT NULL DEFAULT 'RECEPCIONISTA',
    CONSTRAINT pk_recepcionista PRIMARY KEY (id_usuario),
    CONSTRAINT fk_recepcionista_usuario FOREIGN KEY (id_usuario, perfil)
        REFERENCES usuario (id_usuario, perfil) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT ck_recepcionista_perfil CHECK (perfil = 'RECEPCIONISTA')
);

CREATE TABLE administrador (
    id_usuario   INTEGER      NOT NULL,
    perfil       VARCHAR(15)  NOT NULL DEFAULT 'ADMINISTRADOR',
    CONSTRAINT pk_administrador PRIMARY KEY (id_usuario),
    CONSTRAINT fk_administrador_usuario FOREIGN KEY (id_usuario, perfil)
        REFERENCES usuario (id_usuario, perfil) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT ck_administrador_perfil CHECK (perfil = 'ADMINISTRADOR')
);

-- =====================================================================
-- AGENDA: especialidades, consultórios, escalas e bloqueios
-- =====================================================================

CREATE TABLE especialidade (
    id_especialidade SERIAL      NOT NULL,
    nome             VARCHAR(60) NOT NULL,
    CONSTRAINT pk_especialidade PRIMARY KEY (id_especialidade),
    CONSTRAINT uq_especialidade_nome UNIQUE (nome),
    CONSTRAINT ck_especialidade_nome CHECK (btrim(nome) <> '')
);

CREATE TABLE medico_especialidade (
    id_medico        INTEGER NOT NULL,
    id_especialidade INTEGER NOT NULL,
    CONSTRAINT pk_medico_especialidade PRIMARY KEY (id_medico, id_especialidade),
    CONSTRAINT fk_medesp_medico FOREIGN KEY (id_medico)
        REFERENCES medico (id_usuario) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_medesp_especialidade FOREIGN KEY (id_especialidade)
        REFERENCES especialidade (id_especialidade) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE consultorio (
    id_consultorio SERIAL      NOT NULL,
    identificacao  VARCHAR(20) NOT NULL,
    andar          SMALLINT    NOT NULL,
    ativo          BOOLEAN     NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_consultorio PRIMARY KEY (id_consultorio),
    CONSTRAINT uq_consultorio_identificacao UNIQUE (identificacao),
    CONSTRAINT ck_consultorio_andar CHECK (andar BETWEEN -2 AND 50)
);

CREATE TABLE escala_expediente (
    id_escala        SERIAL   NOT NULL,
    id_medico        INTEGER  NOT NULL,
    id_consultorio   INTEGER  NOT NULL,
    dia_semana       SMALLINT NOT NULL,          -- 0 = domingo ... 6 = sábado
    hora_inicio      TIME     NOT NULL,
    hora_fim         TIME     NOT NULL,
    duracao_consulta SMALLINT NOT NULL,          -- minutos
    vigencia_inicio  DATE     NOT NULL,
    vigencia_fim     DATE,                       -- nulo = vigente sem data de término
    CONSTRAINT pk_escala_expediente PRIMARY KEY (id_escala),
    CONSTRAINT fk_escala_medico FOREIGN KEY (id_medico)
        REFERENCES medico (id_usuario) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_escala_consultorio FOREIGN KEY (id_consultorio)
        REFERENCES consultorio (id_consultorio) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT ck_escala_dia_semana CHECK (dia_semana BETWEEN 0 AND 6),
    CONSTRAINT ck_escala_horario CHECK (hora_fim > hora_inicio),
    CONSTRAINT ck_escala_duracao CHECK (duracao_consulta BETWEEN 5 AND 240),
    CONSTRAINT ck_escala_vigencia CHECK (vigencia_fim IS NULL OR vigencia_fim >= vigencia_inicio),
    -- RN02: o mesmo consultório não pode estar em duas escalas que se cruzam
    -- no mesmo dia da semana (horário e vigência sobrepostos)
    CONSTRAINT ex_escala_consultorio EXCLUDE USING gist (
        id_consultorio WITH =,
        dia_semana WITH =,
        tsrange(DATE '2000-01-01' + hora_inicio, DATE '2000-01-01' + hora_fim) WITH &&,
        daterange(vigencia_inicio, COALESCE(vigencia_fim, DATE 'infinity'), '[]') WITH &&
    ),
    -- RN02: o mesmo médico não pode ter duas escalas que se cruzam
    CONSTRAINT ex_escala_medico EXCLUDE USING gist (
        id_medico WITH =,
        dia_semana WITH =,
        tsrange(DATE '2000-01-01' + hora_inicio, DATE '2000-01-01' + hora_fim) WITH &&,
        daterange(vigencia_inicio, COALESCE(vigencia_fim, DATE 'infinity'), '[]') WITH &&
    )
);

CREATE TABLE bloqueio_medico (
    id_bloqueio SERIAL       NOT NULL,
    id_medico   INTEGER      NOT NULL,
    tipo        VARCHAR(15)  NOT NULL,
    inicio      TIMESTAMP    NOT NULL,
    fim         TIMESTAMP    NOT NULL,
    motivo      VARCHAR(200) NOT NULL,
    CONSTRAINT pk_bloqueio_medico PRIMARY KEY (id_bloqueio),
    CONSTRAINT fk_bloqmed_medico FOREIGN KEY (id_medico)
        REFERENCES medico (id_usuario) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT ck_bloqmed_tipo CHECK (tipo IN ('FOLGA', 'FERIAS', 'CONGRESSO', 'AUSENCIA')),
    CONSTRAINT ck_bloqmed_periodo CHECK (fim > inicio)
);

CREATE TABLE bloqueio_consultorio (
    id_bloqueio      SERIAL       NOT NULL,
    id_consultorio   INTEGER      NOT NULL,
    id_administrador INTEGER      NOT NULL,
    tipo             VARCHAR(15)  NOT NULL,
    inicio           TIMESTAMP    NOT NULL,
    fim              TIMESTAMP    NOT NULL,
    motivo           VARCHAR(200) NOT NULL,
    CONSTRAINT pk_bloqueio_consultorio PRIMARY KEY (id_bloqueio),
    CONSTRAINT fk_bloqcons_consultorio FOREIGN KEY (id_consultorio)
        REFERENCES consultorio (id_consultorio) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_bloqcons_administrador FOREIGN KEY (id_administrador)
        REFERENCES administrador (id_usuario) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT ck_bloqcons_tipo CHECK (tipo IN ('MANUTENCAO', 'REFORMA', 'LIMPEZA')),
    CONSTRAINT ck_bloqcons_periodo CHECK (fim > inicio)
);

-- =====================================================================
-- PACIENTES, RESPONSÁVEIS E CONVÊNIOS
-- =====================================================================

-- Normalização (seção 6.4): cep -> cidade, uf. Cidade e UF ficam em uma
-- tabela própria, gravadas uma única vez por CEP; paciente guarda só o CEP.
CREATE TABLE cep (
    cep     CHAR(8)     NOT NULL,
    cidade  VARCHAR(60) NOT NULL,
    uf      CHAR(2)     NOT NULL,
    CONSTRAINT pk_cep PRIMARY KEY (cep),
    CONSTRAINT ck_cep_formato CHECK (cep ~ '^[0-9]{8}$'),
    CONSTRAINT ck_cep_cidade CHECK (btrim(cidade) <> ''),
    CONSTRAINT ck_cep_uf CHECK (uf ~ '^[A-Z]{2}$')
);

CREATE TABLE paciente (
    id_paciente     SERIAL       NOT NULL,
    cpf             CHAR(11)     NOT NULL,
    nome            VARCHAR(100) NOT NULL,
    data_nascimento DATE         NOT NULL,
    telefone        VARCHAR(20)  NOT NULL,
    email           VARCHAR(120),
    logradouro      VARCHAR(120) NOT NULL,
    numero          VARCHAR(10)  NOT NULL,
    complemento     VARCHAR(60),
    bairro          VARCHAR(60)  NOT NULL,
    cep             CHAR(8)      NOT NULL,
    CONSTRAINT pk_paciente PRIMARY KEY (id_paciente),
    CONSTRAINT fk_paciente_cep FOREIGN KEY (cep)
        REFERENCES cep (cep) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT uq_paciente_cpf UNIQUE (cpf),
    CONSTRAINT ck_paciente_cpf CHECK (cpf ~ '^[0-9]{11}$'),
    CONSTRAINT ck_paciente_nome CHECK (btrim(nome) <> ''),
    CONSTRAINT ck_paciente_nascimento CHECK (data_nascimento >= DATE '1900-01-01'),
    CONSTRAINT ck_paciente_email CHECK (email IS NULL OR email LIKE '_%@_%._%')
);

CREATE TABLE responsavel_legal (
    id_responsavel SERIAL       NOT NULL,
    cpf            CHAR(11)     NOT NULL,
    nome           VARCHAR(100) NOT NULL,
    telefone       VARCHAR(20)  NOT NULL,
    CONSTRAINT pk_responsavel_legal PRIMARY KEY (id_responsavel),
    CONSTRAINT uq_responsavel_cpf UNIQUE (cpf),
    CONSTRAINT ck_responsavel_cpf CHECK (cpf ~ '^[0-9]{11}$'),
    CONSTRAINT ck_responsavel_nome CHECK (btrim(nome) <> '')
);

CREATE TABLE paciente_responsavel (
    id_paciente    INTEGER     NOT NULL,
    id_responsavel INTEGER     NOT NULL,
    parentesco     VARCHAR(30) NOT NULL,
    CONSTRAINT pk_paciente_responsavel PRIMARY KEY (id_paciente, id_responsavel),
    CONSTRAINT fk_pacresp_paciente FOREIGN KEY (id_paciente)
        REFERENCES paciente (id_paciente) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_pacresp_responsavel FOREIGN KEY (id_responsavel)
        REFERENCES responsavel_legal (id_responsavel) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT ck_pacresp_parentesco CHECK (btrim(parentesco) <> '')
);

CREATE TABLE convenio (
    id_convenio  SERIAL      NOT NULL,
    nome         VARCHAR(80) NOT NULL,
    registro_ans VARCHAR(10) NOT NULL,
    ativo        BOOLEAN     NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_convenio PRIMARY KEY (id_convenio),
    CONSTRAINT uq_convenio_registro_ans UNIQUE (registro_ans),
    CONSTRAINT ck_convenio_registro_ans CHECK (registro_ans ~ '^[0-9]{6}$'),
    CONSTRAINT ck_convenio_nome CHECK (btrim(nome) <> '')
);

CREATE TABLE carteirinha (
    id_carteirinha  SERIAL      NOT NULL,
    id_paciente     INTEGER     NOT NULL,
    id_convenio     INTEGER     NOT NULL,
    numero          VARCHAR(30) NOT NULL,
    validade_inicio DATE        NOT NULL,
    validade_fim    DATE        NOT NULL,
    CONSTRAINT pk_carteirinha PRIMARY KEY (id_carteirinha),
    CONSTRAINT fk_carteirinha_paciente FOREIGN KEY (id_paciente)
        REFERENCES paciente (id_paciente) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_carteirinha_convenio FOREIGN KEY (id_convenio)
        REFERENCES convenio (id_convenio) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT uq_carteirinha_numero UNIQUE (id_convenio, numero),
    CONSTRAINT ck_carteirinha_validade CHECK (validade_fim >= validade_inicio),
    -- R19: carteirinhas do mesmo paciente no mesmo convênio não se sobrepõem
    CONSTRAINT ex_carteirinha_validade EXCLUDE USING gist (
        id_paciente WITH =,
        id_convenio WITH =,
        daterange(validade_inicio, validade_fim, '[]') WITH &&
    )
);

-- =====================================================================
-- CONSULTA E ÁREA CLÍNICA
-- =====================================================================

CREATE TABLE consulta (
    id_consulta                SERIAL      NOT NULL,
    id_paciente                INTEGER     NOT NULL,
    id_medico                  INTEGER     NOT NULL,
    id_consultorio             INTEGER     NOT NULL,
    id_recepcionista           INTEGER     NOT NULL,
    id_consulta_original       INTEGER,
    data_hora_inicio           TIMESTAMP   NOT NULL,
    data_hora_fim              TIMESTAMP   NOT NULL,
    status                     VARCHAR(12) NOT NULL DEFAULT 'AGENDADA',
    data_hora_agendamento      TIMESTAMP   NOT NULL,
    observacao                 TEXT,
    id_usuario_cancelamento    INTEGER,
    data_hora_cancelamento     TIMESTAMP,
    justificativa_cancelamento TEXT,
    CONSTRAINT pk_consulta PRIMARY KEY (id_consulta),
    CONSTRAINT fk_consulta_paciente FOREIGN KEY (id_paciente)
        REFERENCES paciente (id_paciente) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_consulta_medico FOREIGN KEY (id_medico)
        REFERENCES medico (id_usuario) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_consulta_consultorio FOREIGN KEY (id_consultorio)
        REFERENCES consultorio (id_consultorio) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_consulta_recepcionista FOREIGN KEY (id_recepcionista)
        REFERENCES recepcionista (id_usuario) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_consulta_original FOREIGN KEY (id_consulta_original)
        REFERENCES consulta (id_consulta) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_consulta_usuario_cancel FOREIGN KEY (id_usuario_cancelamento)
        REFERENCES usuario (id_usuario) ON DELETE RESTRICT ON UPDATE CASCADE,
    -- RF08: uma consulta é remarcada no máximo uma vez (relacionamento 1:1)
    CONSTRAINT uq_consulta_original UNIQUE (id_consulta_original),
    CONSTRAINT ck_consulta_status CHECK (status IN
        ('AGENDADA', 'CONFIRMADA', 'REALIZADA', 'CANCELADA', 'FALTOU', 'REMARCADA')),
    CONSTRAINT ck_consulta_horario CHECK (data_hora_fim > data_hora_inicio),
    CONSTRAINT ck_consulta_agendamento CHECK (data_hora_agendamento <= data_hora_inicio),
    CONSTRAINT ck_consulta_nao_remarca_si CHECK (id_consulta_original <> id_consulta),
    -- RN06 / R15: dados de cancelamento existem se e somente se a consulta
    -- foi cancelada, e a justificativa é obrigatória
    CONSTRAINT ck_consulta_cancelamento CHECK (
        (status = 'CANCELADA'
            AND id_usuario_cancelamento IS NOT NULL
            AND data_hora_cancelamento IS NOT NULL
            AND justificativa_cancelamento IS NOT NULL
            AND btrim(justificativa_cancelamento) <> '')
        OR
        (status <> 'CANCELADA'
            AND id_usuario_cancelamento IS NULL
            AND data_hora_cancelamento IS NULL
            AND justificativa_cancelamento IS NULL)
    ),
    -- RN03: o médico não pode ter duas consultas ativas sobrepostas
    CONSTRAINT ex_consulta_medico EXCLUDE USING gist (
        id_medico WITH =,
        tsrange(data_hora_inicio, data_hora_fim) WITH &&
    ) WHERE (status IN ('AGENDADA', 'CONFIRMADA')),
    -- RN03: o consultório não pode ter duas consultas ativas sobrepostas
    CONSTRAINT ex_consulta_consultorio EXCLUDE USING gist (
        id_consultorio WITH =,
        tsrange(data_hora_inicio, data_hora_fim) WITH &&
    ) WHERE (status IN ('AGENDADA', 'CONFIRMADA')),
    -- RN04: o paciente não pode ter duas consultas ativas com o mesmo
    -- médico no mesmo dia
    CONSTRAINT ex_consulta_paciente_dia EXCLUDE USING gist (
        id_paciente WITH =,
        id_medico WITH =,
        (data_hora_inicio::date) WITH =
    ) WHERE (status IN ('AGENDADA', 'CONFIRMADA'))
);

-- Mapeamento do relacionamento "cobre" em tabela própria (seção 4.2): só
-- existe linha para consulta por convênio, sem id_carteirinha nulo em consulta
CREATE TABLE consulta_convenio (
    id_consulta    INTEGER NOT NULL,
    id_carteirinha INTEGER NOT NULL,
    CONSTRAINT pk_consulta_convenio PRIMARY KEY (id_consulta),
    CONSTRAINT fk_consconv_consulta FOREIGN KEY (id_consulta)
        REFERENCES consulta (id_consulta) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_consconv_carteirinha FOREIGN KEY (id_carteirinha)
        REFERENCES carteirinha (id_carteirinha) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE atendimento (
    id_atendimento SERIAL    NOT NULL,
    id_consulta    INTEGER   NOT NULL,
    data_hora      TIMESTAMP NOT NULL,
    sintomas       TEXT      NOT NULL,
    diagnostico    TEXT      NOT NULL,
    observacoes    TEXT,
    CONSTRAINT pk_atendimento PRIMARY KEY (id_atendimento),
    CONSTRAINT fk_atendimento_consulta FOREIGN KEY (id_consulta)
        REFERENCES consulta (id_consulta) ON DELETE RESTRICT ON UPDATE CASCADE,
    -- uma consulta gera no máximo um atendimento (relacionamento 1:1)
    CONSTRAINT uq_atendimento_consulta UNIQUE (id_consulta),
    CONSTRAINT ck_atendimento_sintomas CHECK (btrim(sintomas) <> ''),
    CONSTRAINT ck_atendimento_diagnostico CHECK (btrim(diagnostico) <> '')
);

CREATE TABLE receita (
    id_receita     SERIAL  NOT NULL,
    id_atendimento INTEGER NOT NULL,
    data_emissao   DATE    NOT NULL,
    observacoes    TEXT,
    CONSTRAINT pk_receita PRIMARY KEY (id_receita),
    CONSTRAINT fk_receita_atendimento FOREIGN KEY (id_atendimento)
        REFERENCES atendimento (id_atendimento) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE item_receita (
    id_receita  INTEGER      NOT NULL,
    num_item    SMALLINT     NOT NULL,
    medicamento VARCHAR(120) NOT NULL,
    posologia   VARCHAR(200) NOT NULL,
    duracao     VARCHAR(60)  NOT NULL,
    CONSTRAINT pk_item_receita PRIMARY KEY (id_receita, num_item),
    CONSTRAINT fk_itemrec_receita FOREIGN KEY (id_receita)
        REFERENCES receita (id_receita) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT ck_itemrec_num CHECK (num_item > 0),
    CONSTRAINT ck_itemrec_medicamento CHECK (btrim(medicamento) <> '')
);

CREATE TABLE tipo_exame (
    id_tipo_exame SERIAL       NOT NULL,
    nome          VARCHAR(100) NOT NULL,
    preparo       TEXT,
    CONSTRAINT pk_tipo_exame PRIMARY KEY (id_tipo_exame),
    CONSTRAINT uq_tipo_exame_nome UNIQUE (nome)
);

CREATE TABLE exame_solicitado (
    id_exame                SERIAL    NOT NULL,
    id_atendimento          INTEGER   NOT NULL,
    id_tipo_exame           INTEGER   NOT NULL,
    data_solicitacao        DATE      NOT NULL,
    indicacao_clinica       TEXT      NOT NULL,
    data_realizacao         DATE,
    resultado               TEXT,
    data_registro_resultado TIMESTAMP,
    CONSTRAINT pk_exame_solicitado PRIMARY KEY (id_exame),
    CONSTRAINT fk_exame_atendimento FOREIGN KEY (id_atendimento)
        REFERENCES atendimento (id_atendimento) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_exame_tipo FOREIGN KEY (id_tipo_exame)
        REFERENCES tipo_exame (id_tipo_exame) ON DELETE RESTRICT ON UPDATE CASCADE,
    -- RN10: a realização não pode ser anterior à solicitação
    CONSTRAINT ck_exame_realizacao CHECK (data_realizacao IS NULL OR data_realizacao >= data_solicitacao),
    -- RN10: resultado e data de realização são preenchidos juntos
    CONSTRAINT ck_exame_resultado CHECK ((resultado IS NULL) = (data_realizacao IS NULL)),
    -- o registro do resultado acontece junto com o resultado e não antes da realização
    CONSTRAINT ck_exame_registro CHECK (
        (resultado IS NULL AND data_registro_resultado IS NULL)
        OR (resultado IS NOT NULL AND data_registro_resultado IS NOT NULL
            AND data_registro_resultado >= data_realizacao)
    )
);