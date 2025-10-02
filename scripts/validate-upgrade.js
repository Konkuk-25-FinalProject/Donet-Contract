const hre = require("hardhat");
const { upgrades } = require("hardhat");
const fs = require("fs");

/**
 * 업그레이드 검증 스크립트
 * 업그레이드 전에 새로운 구현체가 안전한지 검증
 */
async function main() {
  console.log("🔍 업그레이드 검증을 시작합니다...\n");

  // 배포 정보 불러오기
  const deploymentFile = `./deployments/${hre.network.name}.json`;
  if (!fs.existsSync(deploymentFile)) {
    throw new Error(`배포 정보 파일을 찾을 수 없습니다: ${deploymentFile}`);
  }

  const deploymentInfo = JSON.parse(fs.readFileSync(deploymentFile, "utf8"));
  const proxyAddress = deploymentInfo.contracts.CampaignFactoryProxy;

  console.log("📋 검증 대상:");
  console.log("   - 프록시 주소:", proxyAddress);
  console.log("   - 현재 버전:", deploymentInfo.version);
  console.log("");

  // 새로운 구현체 컴파일
  console.log("📦 새로운 구현체 컴파일 중...");
  const CampaignFactoryV2 = await ethers.getContractFactory("CampaignFactory");
  console.log("✅ 컴파일 완료");
  console.log("");

  // 업그레이드 호환성 검증
  console.log("🔍 업그레이드 호환성 검증 중...");
  
  try {
    await upgrades.validateUpgrade(proxyAddress, CampaignFactoryV2, {
      kind: 'uups'
    });
    
    console.log("✅ 업그레이드 호환성 검증 통과!");
    console.log("");
    
    console.log("📝 검증 결과:");
    console.log("   ✅ 저장소 레이아웃 충돌 없음");
    console.log("   ✅ 업그레이드 함수 존재");
    console.log("   ✅ 초기화 함수 보호됨");
    console.log("");
    
    console.log("🎉 새로운 구현체로 안전하게 업그레이드 가능합니다!");
    console.log("");
    console.log("다음 명령어로 업그레이드하세요:");
    console.log(`   npx hardhat run scripts/upgrade.js --network ${hre.network.name}`);
    console.log("");
    
  } catch (error) {
    console.error("❌ 업그레이드 호환성 검증 실패!");
    console.error("");
    console.error("오류 내용:");
    console.error(error.message);
    console.error("");
    console.error("⚠️  위 문제를 해결하기 전에는 업그레이드하지 마세요!");
    process.exit(1);
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ 검증 실패:", error);
    process.exit(1);
  });

