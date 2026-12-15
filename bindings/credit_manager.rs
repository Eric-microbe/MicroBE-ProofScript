pub const WASM: &[u8] = soroban_sdk::contractfile!(
    file = "credit_manager.wasm",
    sha256 = "ad629f4f0d264538f6912068551e42cbe38c32e9542c49746b86561853a3659f"
);
#[soroban_sdk::contractargs(name = "Args")]
#[soroban_sdk::contractclient(name = "Client")]
pub trait Contract {
    fn initialize(
        env: soroban_sdk::Env,
        admin: soroban_sdk::Address,
        eurc: soroban_sdk::Address,
    ) -> Result<(), Error>;
    fn set_operator(
        env: soroban_sdk::Env,
        op: soroban_sdk::Address,
    ) -> Result<(), Error>;
    fn register_port(
        env: soroban_sdk::Env,
        issuer: soroban_sdk::Address,
        water: soroban_sdk::Address,
        elec: soroban_sdk::Address,
        treasury: soroban_sdk::Address,
        tariff_water: i128,
        tariff_elec: i128,
    ) -> Result<u32, Error>;
    fn register_borne(
        env: soroban_sdk::Env,
        marina_id: u32,
        borne_id: soroban_sdk::String,
    ) -> Result<(), Error>;
    fn set_tariff(
        env: soroban_sdk::Env,
        marina_id: u32,
        tariff_water: i128,
        tariff_elec: i128,
    ) -> Result<(), Error>;
    fn purchase_credits(
        env: soroban_sdk::Env,
        marina_id: u32,
        boater: soroban_sdk::Address,
        eur_amount: i128,
    ) -> Result<(), Error>;
    fn batch_purchase(
        env: soroban_sdk::Env,
        marina_id: u32,
        boaters: soroban_sdk::Vec<soroban_sdk::Address>,
        eur_amount: i128,
    ) -> Result<(), Error>;
    fn consume_credits(
        env: soroban_sdk::Env,
        borne_id: soroban_sdk::String,
        boater: soroban_sdk::Address,
        water_credits: i128,
        elec_credits: i128,
    ) -> Result<(), Error>;
    fn refund_credits(
        env: soroban_sdk::Env,
        marina_id: u32,
        boater: soroban_sdk::Address,
        water_credits: i128,
        elec_credits: i128,
    ) -> Result<(), Error>;
    fn cash_out(
        env: soroban_sdk::Env,
        marina_id: u32,
        eur_amount: i128,
    ) -> Result<(), Error>;
    fn get_admin(env: soroban_sdk::Env) -> Option<soroban_sdk::Address>;
    fn get_eurc(env: soroban_sdk::Env) -> Option<soroban_sdk::Address>;
    fn get_operator(env: soroban_sdk::Env) -> Option<soroban_sdk::Address>;
    fn get_marina(env: soroban_sdk::Env, marina_id: u32) -> Option<Marina>;
    fn get_marina_by_borne(
        env: soroban_sdk::Env,
        borne_id: soroban_sdk::String,
    ) -> Option<u32>;
    fn marina_count(env: soroban_sdk::Env) -> u32;
}
#[soroban_sdk::contracttype]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct Marina {
    pub elec: soroban_sdk::Address,
    pub eur_position: i128,
    pub issuer: soroban_sdk::Address,
    pub tariff_elec: i128,
    pub tariff_water: i128,
    pub treasury: soroban_sdk::Address,
    pub water: soroban_sdk::Address,
}
#[soroban_sdk::contracttype]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub enum StoreKey {
    Admin,
    Eurc,
    Operator,
    Registry,
    NextId,
    Borne(soroban_sdk::String),
}
#[soroban_sdk::contracterror]
#[derive(Debug, Copy, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub enum Error {
    AlreadyInitialized = 1,
    NotInitialized = 2,
    Unauthorized = 3,
    NotSacAdmin = 4,
    MarinaNotFound = 5,
    BorneNotFound = 6,
    BorneExists = 7,
    InvalidAmount = 8,
    InvalidTariff = 9,
    InsufficientPosition = 10,
    BatchTooLarge = 11,
    RefundFloorZero = 12,
}
#[soroban_sdk::contractevent(topics = ["init"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct Initialized {
    #[topic]
    pub admin: soroban_sdk::Address,
    pub eurc: soroban_sdk::Address,
}
#[soroban_sdk::contractevent(topics = ["operator"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct OperatorSet {
    #[topic]
    pub operator: soroban_sdk::Address,
}
#[soroban_sdk::contractevent(topics = ["port"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct PortRegistered {
    #[topic]
    pub marina_id: u32,
    pub issuer: soroban_sdk::Address,
}
#[soroban_sdk::contractevent(topics = ["borne"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct BorneRegistered {
    #[topic]
    pub borne_id: soroban_sdk::String,
    pub marina_id: u32,
}
#[soroban_sdk::contractevent(topics = ["tariff"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct TariffSet {
    #[topic]
    pub marina_id: u32,
    pub tariff_water: i128,
    pub tariff_elec: i128,
}
#[soroban_sdk::contractevent(topics = ["purchase"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct Purchased {
    #[topic]
    pub boater: soroban_sdk::Address,
    pub marina_id: u32,
    pub eur_amount: i128,
    pub water_credits: i128,
    pub elec_credits: i128,
}
#[soroban_sdk::contractevent(topics = ["consume"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct Consumed {
    #[topic]
    pub boater: soroban_sdk::Address,
    pub borne_id: soroban_sdk::String,
    pub marina_id: u32,
    pub water_credits: i128,
    pub elec_credits: i128,
}
#[soroban_sdk::contractevent(topics = ["refund"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct Refunded {
    #[topic]
    pub boater: soroban_sdk::Address,
    pub marina_id: u32,
    pub water_credits: i128,
    pub elec_credits: i128,
    pub eur_amount: i128,
}
#[soroban_sdk::contractevent(topics = ["cashout"], data_format = "vec")]
#[derive(Debug, Clone, Eq, PartialEq, Ord, PartialOrd)]
pub struct CashOut {
    #[topic]
    pub marina_id: u32,
    pub eur_amount: i128,
    pub treasury: soroban_sdk::Address,
}

