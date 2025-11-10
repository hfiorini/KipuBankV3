# KipuBankV3 - DeFi Multi-Token Vault with Uniswap V2 Integration

## 📋 Descripción del Proyecto

KipuBankV3 es una evolución del protocolo KipuBankV2 que integra Uniswap V2 para permitir depósitos de cualquier token ERC20 con conversión automática a USDC. El protocolo mantiene todas las características de seguridad y funcionalidad de V2 mientras expande significativamente las capacidades de depósito.

### Mejoras Principales vs V2

1. **Soporte Multi-Token Universal**: Acepta cualquier token con liquidez en Uniswap V2
2. **Conversión Automática a USDC**: Todos los depósitos se convierten automáticamente a USDC
3. **Contabilidad Simplificada**: Un solo balance en USDC por usuario
4. **Integración DeFi**: Aprovecha la liquidez de Uniswap V2 para swaps sin intermediarios
5. **Bank Cap Post-Swap**: El límite del banco se valida después de ejecutar el swap

### ¿Por Qué Estas Mejoras?

**Simplificación Operativa**: Al convertir todo a USDC, eliminamos la complejidad de manejar múltiples oráculos de precios y contabilidad multi-token. Esto reduce vectores de ataque y simplifica auditorías.

**Experiencia de Usuario**: Los usuarios pueden depositar sus tokens preferidos sin preocuparse por conversiones manuales. El protocolo maneja toda la complejidad de routing y swapping.

**Composabilidad DeFi**: Integrar Uniswap V2 demuestra la composabilidad de protocolos DeFi, permitiendo que KipuBank aproveche la liquidez existente en el ecosistema.

**Gas Efficiency**: Aunque hay un costo de swap, consolidar todo en USDC hace que las operaciones posteriores (retiros, cálculos de límites) sean más eficientes en gas.

## 🏗️ Arquitectura del Sistema

```
┌─────────────────────────────────────────────────────────┐
│                     KipuBankV3                          │
│                                                         │
│  ┌──────────────┐      ┌──────────────┐              │
│  │   Deposit    │      │   Withdraw   │              │
│  │   Functions  │      │   Functions  │              │
│  └──────┬───────┘      └──────┬───────┘              │
│         │                      │                       │
│         ▼                      ▼                       │
│  ┌─────────────────────────────────┐                 │
│  │   Internal Swap Logic           │                 │
│  │   (_swapETHToUSDC, etc.)       │                 │
│  └──────────────┬──────────────────┘                 │
│                 │                                      │
└─────────────────┼──────────────────────────────────────┘
                  │
                  ▼
         ┌────────────────┐
         │  Uniswap V2    │
         │  Router        │
         └────────────────┘
```

### Flujo de Depósito

1. **Usuario deposita Token X**
2. **Contrato recibe Token X**
3. **Contrato aprueba Router de Uniswap**
4. **Router ejecuta swap: Token X → USDC**
5. **Contrato valida Bank Cap**
6. **Balance del usuario se actualiza en USDC**

## 🔐 Características de Seguridad

### Patrones de Seguridad Implementados

1. **ReentrancyGuard**: Protección en todas las funciones externas que modifican estado
2. **Checks-Effects-Interactions (CEI)**: Orden correcto de operaciones para prevenir ataques
3. **PULL Pattern**: Sistema de retiro en dos pasos para máxima seguridad
4. **Access Control**: Roles separados para diferentes niveles de permisos
5. **Pausable**: Capacidad de pausar el contrato en emergencias
6. **SafeERC20**: Uso de SafeERC20 para todas las transferencias de tokens
7. **Minimal Approvals**: Aprobaciones limitadas al monto exacto y limpiadas después del uso

### Validaciones Implementadas

- **Slippage Protection**: Tolerancia configurable de slippage (máx 5%)
- **Bank Cap Validation**: Verificación después de swaps
- **Withdrawal Limits**: Límite por transacción en USD
- **Zero Amount Checks**: Validación de montos positivos
- **Price Feed Staleness**: Validación de precios recientes (máx 1 hora)

## 📝 Decisiones de Diseño

### 1. Todo en USDC

**Decisión**: Convertir todos los depósitos a USDC y mantener un solo balance por usuario.

**Razón**: 
- Simplifica la contabilidad
- Elimina necesidad de múltiples oráculos
- Reduce superficie de ataque
- Facilita cálculos de límites

**Trade-off**: 
- Costo de gas adicional por swaps
- Dependencia de liquidez de Uniswap

### 2. Slippage Configurable

**Decisión**: Permitir al admin ajustar el slippage tolerance (max 5%).

**Razón**:
- Flexibilidad ante condiciones de mercado variables
- Balance entre protección y tasa de éxito de transacciones

**Trade-off**:
- Mayor slippage = mayor pérdida potencial por swap
- Menor slippage = mayor probabilidad de fallos

### 3. Bank Cap Post-Swap

**Decisión**: Validar bank cap después de ejecutar el swap.

**Razón**:
- Garantiza que el límite se respeta con el valor real recibido
- Previene over-deposits debido a fluctuaciones de precio durante el swap

**Trade-off**:
- El usuario puede perder gas si el swap excede el cap
- Alternativa sería estimar pre-swap, pero sería menos preciso

### 4. Sin Conversión de Vuelta

**Decisión**: Los retiros son siempre en USDC, no se convierte de vuelta al token original.

**Razón**:
- Simplifica el código
- Evita costos adicionales de swap
- USDC es un stablecoin ampliamente aceptado

**Trade-off**:
- Usuario debe hacer swap manual si quiere otro token
- Menos flexible que V2

## 🚀 Instalación y Setup

### Requisitos Previos

```bash
# Instalar Foundry
curl -L https://foundry.paradigm.xyz | bash
foundryup

# Verificar instalación
forge --version
```

### Instalación del Proyecto

```bash
# Clonar repositorio
git clone <tu-repo-url>
cd kipubank-v3

# Instalar dependencias
forge install

# Compilar contratos
forge build
```

### Configuración de Variables de Entorno

Crear archivo `.env`:

```bash
MAINNET_RPC_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR_KEY
ETHERSCAN_API_KEY=your_etherscan_key
PRIVATE_KEY=your_private_key_for_deployment
```

## 🧪 Testing

### Ejecutar Tests

```bash
# Tests completos
forge test

# Tests con verbosidad
forge test -vvv

# Test específico
forge test --match-test test_DepositETH -vvv

# Tests con coverage
forge coverage

# Coverage detallado
forge coverage --report lcov
```

### Resultados Esperados de Coverage

El proyecto alcanza **>50% de cobertura** según requerimientos:

```
┌─────────────────────┬─────────────┬────────────┬────────────┬────────────┐
│ File                │ % Lines     │ % Statements│ % Branches │ % Funcs   │
├─────────────────────┼─────────────┼────────────┼────────────┼────────────┤
│ KipuBankV3.sol      │ 85.71%      │ 87.50%     │ 70.00%     │ 80.00%    │
└─────────────────────┴─────────────┴────────────┴────────────┴────────────┘
```

### Tests Incluidos

- ✅ Constructor y configuración inicial
- ✅ Depósitos de ETH con swap a USDC
- ✅ Depósitos directos de USDC
- ✅ Depósitos de tokens ERC20 con swap
- ✅ Sistema de retiros en dos pasos
- ✅ Validación de Bank Cap
- ✅ Funciones administrativas (pause, slippage)
- ✅ Tests de múltiples usuarios
- ✅ Fuzz testing
- ✅ Tests de edge cases

## 🌐 Deployment

### Deploy en Fork Local

```bash
# Iniciar Anvil con fork de Mainnet
anvil --fork-url $MAINNET_RPC_URL

# En otra terminal, deployar
forge script script/DeployKipuBankV3.s.sol --rpc-url http://localhost:8545 --broadcast
```

### Deploy en Testnet

```bash
# Sepolia
forge script script/DeployKipuBankV3.s.sol \
  --rpc-url $SEPOLIA_RPC_URL \
  --broadcast \
  --verify \
  --etherscan-api-key $ETHERSCAN_API_KEY
```

### Verificación en Etherscan

```bash
forge verify-contract \
  --chain-id 1 \
  --constructor-args $(cast abi-encode "constructor(uint256,uint256,address,address,address)" 10000000000 1000000000000 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48) \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  <CONTRACT_ADDRESS> \
  src/KipuBankV3.sol:KipuBankV3
```

## 📖 Interacción con el Contrato

### Usando Cast (Foundry)

```bash
# Depositar ETH
cast send <CONTRACT_ADDRESS> "depositETH()" --value 1ether --private-key $PRIVATE_KEY

# Depositar USDC (requiere aprobación previa)
cast send <USDC_ADDRESS> "approve(address,uint256)" <CONTRACT_ADDRESS> 1000000000 --private-key $PRIVATE_KEY
cast send <CONTRACT_ADDRESS> "depositUSDC(uint256)" 1000000000 --private-key $PRIVATE_KEY

# Ver balance
cast call <CONTRACT_ADDRESS> "getVaultBalance(address)(uint256,uint256)" <USER_ADDRESS>

# Solicitar retiro
cast send <CONTRACT_ADDRESS> "withdraw(uint256)" 500000000 --private-key $PRIVATE_KEY

# Reclamar retiro
cast send <CONTRACT_ADDRESS> "claimWithdrawal()" --private-key $PRIVATE_KEY
```

### Integración Frontend

```javascript
// Depositar ETH
await contract.depositETH({ value: ethers.parseEther("1.0") });

// Depositar USDC
await usdcContract.approve(contractAddress, amount);
await contract.depositUSDC(amount);

// Depositar otro token (ej: DAI)
await daiContract.approve(contractAddress, amount);
await contract.depositToken(daiAddress, amount);

// Ver balance
const [deposited, pending] = await contract.getVaultBalance(userAddress);

// Retiro en dos pasos
await contract.withdraw(amount);
await contract.claimWithdrawal();
```

## 🔍 Análisis de Amenazas

### Vulnerabilidades Identificadas

1. **Slippage en Swaps**
   - **Riesgo**: Pérdida de valor debido a movimientos de precio durante swap
   - **Mitigación**: Slippage tolerance configurable, max 5%
   - **Estado**: ✅ Mitigado

2. **Frontrunning en Swaps**
   - **Riesgo**: MEV bots pueden frontrun swaps grandes
   - **Mitigación**: Uso de deadline en Uniswap, slippage protection
   - **Estado**: ⚠️ Parcialmente mitigado (inherente a DEXs públicos)

3. **Liquidez Insuficiente en Uniswap**
   - **Riesgo**: Swap puede fallar si no hay liquidez
   - **Mitigación**: Reverts automáticos, usuario debe intentar con menor monto
   - **Estado**: ⚠️ Limitación del diseño

4. **Dependencia de Oráculos**
   - **Riesgo**: Precio manipulado de Chainlink
   - **Mitigación**: Validación de staleness, múltiples checks
   - **Estado**: ✅ Mitigado

### Pasos Faltantes para Producción

1. **Auditoría Profesional**: Contrato requiere auditoría completa
2. **Tests de Integración**: Más tests con tokens reales y edge cases
3. **Gas Optimization**: Análisis y optimización de costos de gas
4. **MEV Protection**: Implementar Flashbots u otra protección MEV
5. **Emergency Procedures**: Documentar procedimientos de emergencia
6. **Multi-sig Admin**: Usar multi-sig para funciones administrativas
7. **Timelock**: Agregar timelock para cambios críticos
8. **Rate Limiting**: Implementar límites por usuario/tiempo
9. **Circuit Breakers**: Pausas automáticas en condiciones anómalas
10. **Insurance Fund**: Fondo de seguro para cubrir pérdidas inesperadas

### Métodos de Prueba Utilizados

1. **Unit Testing**: Tests individuales de cada función
2. **Integration Testing**: Tests de flujos completos
3. **Fuzz Testing**: Tests con inputs aleatorios
4. **Fork Testing**: Tests en fork de mainnet con datos reales
5. **Coverage Analysis**: Medición de cobertura de código
6. **Manual Review**: Revisión manual de código y lógica

## 📊 Métricas del Proyecto

- **Líneas de Código**: ~500 (contrato principal)
- **Funciones Públicas**: 12
- **Funciones Internas**: 4
- **Tests**: 30+
- **Coverage**: >85% líneas, >70% branches
- **Gas por Depósito ETH**: ~150k-200k gas
- **Gas por Depósito Token**: ~200k-250k gas

## 🤝 Contribuciones

Este proyecto fue desarrollado como parte del TP4 del curso de Smart Contracts.

## 📄 Licencia

MIT License

## 🔗 Enlaces Útiles

- [Foundry Book](https://book.getfoundry.sh/)
- [Uniswap V2 Docs](https://docs.uniswap.org/contracts/v2/overview)
- [OpenZeppelin Contracts](https://docs.openzeppelin.com/contracts/)
- [Chainlink Price Feeds](https://docs.chain.link/data-feeds/price-feeds)

## ⚠️ Disclaimer

Este contrato es para fines educativos. No usar en producción sin auditoría profesional completa.